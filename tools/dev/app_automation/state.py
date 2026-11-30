"""Read-only assertions over synthetic TDAT session databases and draft slots."""

from contextlib import closing
from datetime import datetime, timezone
import hashlib
import json
import sqlite3

TABLES = (
    "categories", "projects", "tasks", "task_parent_links", "task_tags",
    "task_dependencies", "task_checklist_groups", "task_checklist", "fixed_events",
    "work_sessions", "sync_journal", "sync_capture_context", "smart_import_receipts",
)


def database_state(profile):
    path = profile / "life_manager.sqlite"
    if not path.is_file():
        return None
    with closing(sqlite3.connect(path.as_uri() + "?mode=ro", uri=True, timeout=0.5)) as db:
        db.execute("BEGIN")
        schema = db.execute("PRAGMA user_version").fetchone()[0]
        if not schema:
            return None
        existing = {row[0] for row in db.execute("SELECT name FROM sqlite_master WHERE type='table'")}
        tables = {}
        for name in TABLES:
            if name not in existing:
                continue
            rows = sorted(db.execute(f"SELECT * FROM {name}").fetchall(), key=repr)
            tables[name] = {"count": len(rows), "sha256": hashlib.sha256(repr(rows).encode()).hexdigest()}
        return {"schema": schema, "tables": tables}


def draft_state(profile, title, row_id=None):
    records = []
    for path in (profile / "smart_import").glob("draft-[01].json"):
        record = json.loads(path.read_text(encoding="utf-8"))
        version, sequence, payload = (record[key] for key in ("version", "sequence", "payload"))
        digest = hashlib.sha256(f"1:{sequence}:{payload}".encode()).hexdigest()
        if (type(sequence) is not int or sequence < 1 or version != 1 or
                sequence % 2 != int(path.stem[-1]) or record["digest"] != digest):
            raise RuntimeError(f"Invalid durable draft slot: {path.name}")
        records.append((sequence, json.loads(payload), record["digest"]))
    if not records:
        return None
    if len({entry[0] for entry in records}) != len(records):
        raise RuntimeError("Duplicate durable draft sequences.")
    sequence, draft, digest = max(records)
    doc = draft["content"]["document"]
    if doc["title"] != title:
        return None
    state = {"id": draft["id"], "sequence": sequence, "revision": draft["revision"],
             "digest": digest, "slots": len(records), "rowCount": len(doc["rows"])}
    if row_id:
        (row,) = [row for row in doc["rows"] if row["id"] == row_id]
        state["row"] = {key: row["fields"].get(key) for key in ("title", "startsAt", "endsAt")}
        state["row"]["id"] = row["id"]
        for field in ("startsAt", "endsAt"):
            value = state["row"][field]
            if value:
                state["row"][field] = datetime.fromisoformat(value).astimezone(
                    timezone.utc).isoformat(timespec="milliseconds").replace("+00:00", "Z")
        related = [item for item in doc["rows"] if item["id"] != row_id]
        state["otherRowsSha256"] = hashlib.sha256(
            json.dumps(related, sort_keys=True).encode()).hexdigest()
    return state


def assert_subset(actual, expected, location="state"):
    if isinstance(expected, dict) and isinstance(actual, dict):
        for key, value in expected.items():
            if key not in actual:
                raise AssertionError(f"{location}.{key} is absent.")
            assert_subset(actual[key], value, f"{location}.{key}")
    elif type(actual) is not type(expected) or actual != expected:
        raise AssertionError(f"{location}: expected {expected!r}, observed {actual!r}.")
