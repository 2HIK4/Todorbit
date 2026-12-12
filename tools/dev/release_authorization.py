"""Owner-side TDAT approval ledger. Never runs a production operation or reads a private key."""

import argparse
import base64
from contextlib import closing
import hashlib
import json
import os
from pathlib import Path
import re
import secrets
import shutil
import sqlite3
import subprocess
import tempfile
import time


APPROVAL_NAMESPACE = "tdat-release-approval@todorbit"
COMPATIBILITY_NAMESPACE = "tdat-stable-compatibility@todorbit"
REPOSITORY = "2HIK4/Todorbit"
APPROVAL_SECONDS = 3600
MAX_DOCUMENT_BYTES = 64 * 1024
SNAPSHOT_FIELDS = {"source", "stable", "windows", "android"}
CONTEXT_FIELDS = SNAPSHOT_FIELDS | {"operation", "payload", "signing", "compatibility", "verification"}
COMPATIBILITY_CHECKS = {"windows-upgrade-and-migration", "android-upgrade-and-migration"}


class Rejected(ValueError):
    """Evidence failed a release approval requirement."""


def canonical(document):
    return (json.dumps(document, sort_keys=True, separators=(",", ":"), ensure_ascii=True) + "\n").encode("ascii")


def parse_document(raw):
    if len(raw) > MAX_DOCUMENT_BYTES:
        raise Rejected("Evidence document is too large.")
    data = json.loads(raw)
    if not isinstance(data, dict) or canonical(data) != raw:
        raise Rejected("Use the exact canonical TDAT document.")
    return data


def read_limited(path):
    with path.open("rb") as stream:
        raw = stream.read(MAX_DOCUMENT_BYTES + 1)
    if len(raw) > MAX_DOCUMENT_BYTES:
        raise Rejected("Evidence document is too large.")
    return raw


def is_hex(value, size=64):
    return isinstance(value, str) and re.fullmatch(f"[0-9a-f]{{{size}}}", value) is not None


def validate_snapshot(snapshot):
    if not isinstance(snapshot, dict) or set(snapshot) != SNAPSHOT_FIELDS or not is_hex(snapshot["source"], 40):
        raise Rejected("Candidate source and Stable and package fingerprints are required.")
    if any(not is_hex(snapshot[key]) for key in SNAPSHOT_FIELDS - {"source"}):
        raise Rejected("Invalid Stable or package fingerprint.")
    return snapshot


def validate_context(context):
    if not isinstance(context, dict) or set(context) != CONTEXT_FIELDS:
        raise Rejected("The protected executor must supply an exact operation context.")
    validate_snapshot({key: context[key] for key in SNAPSHOT_FIELDS})
    if context["operation"] != "StablePromotion":
        raise Rejected("This authority currently handles Stable promotion only.")
    if any(not is_hex(context[key]) for key in {"payload", "signing", "compatibility", "verification"}):
        raise Rejected("Exact operation payload, signing, compatibility and verification digests are required.")
    return context


def normalize_key(public_key, fingerprint):
    fields = public_key.split()
    if len(fields) != 2 or fields[0] != "ssh-ed25519":
        raise Rejected("Expected the enrolled Ed25519 public key.")
    blob = base64.b64decode(fields[1], validate=True)
    if len(blob) != 51 or blob[:19] != b"\x00\x00\x00\x0bssh-ed25519\x00\x00\x00\x20":
        raise Rejected("Malformed Ed25519 public key.")
    digest = base64.b64encode(hashlib.sha256(blob).digest()).decode("ascii").rstrip("=")
    if fingerprint != "SHA256:" + digest:
        raise Rejected("Owner public key fingerprint does not match.")
    return "ssh-ed25519 " + base64.b64encode(blob).decode("ascii")


def verify_signature(raw, signature, public_key, namespace):
    lines = signature.splitlines()
    if (len(signature) > MAX_DOCUMENT_BYTES or len(lines) < 3
            or lines[0] != b"-----BEGIN SSH SIGNATURE-----" or lines[-1] != b"-----END SSH SIGNATURE-----"):
        raise Rejected("Expected an armored OpenSSH signature.")
    tool = shutil.which("ssh-keygen")
    if not tool:
        raise Rejected("OpenSSH ssh-keygen is required.")
    with tempfile.TemporaryDirectory(prefix="tdat-public-signature-") as folder:
        signers = Path(folder) / "allowed_signers"
        signature_path = Path(folder) / "evidence.sig"
        signers.write_text(f'todorbit-owner namespaces="{namespace}" {public_key}\n', encoding="ascii")
        signature_path.write_bytes(signature)
        result = subprocess.run(
            [tool, "-Y", "verify", "-f", str(signers), "-I", "todorbit-owner",
             "-n", namespace, "-s", str(signature_path)],
            input=raw, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=15, check=False,
            env={k: v for k, v in os.environ.items()
                 if k.upper() not in {"TDAT_PROMOTION_TOKEN", "TDAT_RULES_TOKEN", "GH_TOKEN", "GITHUB_TOKEN",
                                      "SSH_AUTH_SOCK"}},
        )
    if result.returncode:
        raise Rejected("Signature did not verify against the enrolled owner and evidence namespace.")


def compatibility_statement(snapshot, receipts):
    validate_snapshot(snapshot)
    if not isinstance(receipts, dict) or set(receipts) != COMPATIBILITY_CHECKS:
        raise Rejected("Both Windows and Android upgrade and migration receipts are required.")
    if any(not is_hex(value) for value in receipts.values()):
        raise Rejected("Compatibility receipts must be SHA-256 digests.")
    return {"schema": 1, "repository": REPOSITORY, "candidate": snapshot, "passedReceipts": receipts}


def verify_compatibility(snapshot, raw, signature, public_key):
    document = parse_document(raw)
    expected = compatibility_statement(snapshot, document.get("passedReceipts"))
    if canonical(expected) != raw:
        raise Rejected("Compatibility evidence does not match the current candidate and Stable baseline.")
    verify_signature(raw, signature, public_key, COMPATIBILITY_NAMESPACE)
    return hashlib.sha256(raw).hexdigest()


def require_compatibility(context, evidence, public_key):
    snapshot = {key: context[key] for key in SNAPSHOT_FIELDS}
    raw, signature = evidence
    if verify_compatibility(snapshot, raw, signature, public_key) != context["compatibility"]:
        raise Rejected("The signed compatibility statement differs from the operation evidence.")


def snapshot_from_request(request):
    if request.get("Operation") != "StablePromotion" or not is_hex(request.get("RequestFingerprint")):
        raise Rejected("TDAT must establish the exact Stable promotion request first.")
    snapshot = validate_snapshot(request.get("StableCompatibilitySnapshot"))
    if snapshot != {
        "source": request["SourceCommit"], "stable": request["StableBaseline"]["Fingerprint"],
        "windows": request["WindowsInventory"], "android": request["AndroidInventory"],
    }:
        raise Rejected("The Stable promotion snapshot differs from the TDAT request.")
    return snapshot


def promotion_payload(request, pull_request):
    snapshot = snapshot_from_request(request)
    stable_head = request["StableBaseline"]["Commit"]
    if not is_hex(stable_head, 40) or type(pull_request) is not int or pull_request <= 0:
        raise Rejected("The operation payload must identify the reviewed Stable PR and exact base and head.")
    return {"repository": REPOSITORY, "branch": "main", "expectedStableHead": stable_head,
            "candidateHead": snapshot["source"], "pullRequest": pull_request}


def write_new(path, raw):
    with path.open("xb") as output:
        output.write(raw)


def prepare_context(request, signing_raw, verification_raw, payload_raw, compatibility, public_key, android_signer):
    snapshot = snapshot_from_request(request)
    signing = json.loads(signing_raw)
    expected_signing = {
        "SourceCommit": snapshot["source"], "Status": "Passed",
        "StableBaselineFingerprint": snapshot["stable"],
        "WindowsInventory": snapshot["windows"], "AndroidInventory": snapshot["android"],
    }
    if (signing.get("ProductionAuthorized") is not False
            or any(signing.get(field) != value for field, value in expected_signing.items())):
        raise Rejected("Signing verification must pass for the exact current packages, source and Stable baseline.")
    evidence = {}
    for check in signing["Checks"]:
        artifact, kind, digest = check["Artifact"], check["Kind"], check["Sha256"]
        if (not isinstance(artifact, str) or kind not in {"Provenance", "ApkSignature"}
                or not is_hex(digest) or check["Status"] != "PASS" or (artifact, kind) in evidence):
            raise Rejected("Signing evidence must contain unique passing checks for the exact artifact bytes.")
        evidence[artifact, kind] = digest
    provenance = {name: digest for (name, kind), digest in evidence.items() if kind == "Provenance"}
    signatures = {name: digest for (name, kind), digest in evidence.items() if kind == "ApkSignature"}
    if (len(provenance) != 5 or len(signatures) != 3
            or signatures != {name: digest for name, digest in provenance.items() if name.endswith(".apk")}
            or not is_hex(android_signer) or signing.get("AndroidSignerSha256") != android_signer):
        raise Rejected("Five provenance checks and all three matching Android signer checks are required.")
    verification = json.loads(verification_raw)
    required = {"Governance", "Changed verification", "Package configuration"}
    passed = {gate["Gate"]: gate for gate in verification.get("GateResults", [])
              if gate.get("Status") == "Passed" and gate.get("ReceiptId") and is_hex(gate.get("ReceiptHash"))}
    if verification.get("SourceCommit") != snapshot["source"] or not required <= passed.keys():
        raise Rejected("Exact-source Governance, Changed and package configuration checks must pass.")
    payload = parse_document(payload_raw)
    if payload != promotion_payload(request, payload.get("pullRequest")):
        raise Rejected("The operation payload must identify the reviewed Stable PR and exact base and head.")
    signing_identity = {
        **expected_signing, "androidSigner": signing["AndroidSignerSha256"],
        "checks": sorted((name, kind, digest) for (name, kind), digest in evidence.items()),
    }
    verification_identity = {gate: passed[gate]["ReceiptHash"] for gate in required - {"Package configuration"}}
    return validate_context({
        **snapshot, "operation": "StablePromotion",
        "payload": hashlib.sha256(payload_raw).hexdigest(),
        "verification": hashlib.sha256(canonical(verification_identity)).hexdigest(),
        "signing": hashlib.sha256(canonical(signing_identity)).hexdigest(),
        "compatibility": verify_compatibility(snapshot, *compatibility, public_key),
    })


def init_ledger(path, public_key, fingerprint):
    key = normalize_key(public_key, fingerprint)
    # Exclusive creation prevents an enrollment command from resetting existing reservations.
    with path.open("xb"):
        pass
    with closing(sqlite3.connect(path)) as db, db:
        db.executescript("""
            CREATE TABLE authority (identity TEXT NOT NULL, public_key TEXT NOT NULL, fingerprint TEXT NOT NULL);
            CREATE TABLE requests (
                nonce TEXT PRIMARY KEY, document BLOB NOT NULL, status TEXT NOT NULL
                CHECK (status IN ('issued', 'invalidated', 'reserved'))
            );
            CREATE TABLE reservations (
                operation TEXT NOT NULL, source TEXT NOT NULL, nonce TEXT UNIQUE NOT NULL,
                reserved_at INTEGER NOT NULL, PRIMARY KEY (operation, source)
            );
            CREATE TABLE promotion_attempts (
                nonce TEXT PRIMARY KEY, payload BLOB NOT NULL, merge_sha TEXT,
                closed_unmerged INTEGER NOT NULL DEFAULT 0 CHECK (closed_unmerged IN (0, 1))
            );
            CREATE UNIQUE INDEX single_pending_promotion ON promotion_attempts ((1))
                WHERE merge_sha IS NULL AND closed_unmerged = 0;
        """)
        db.execute("INSERT INTO authority VALUES (?, ?, ?)", (secrets.token_hex(32), key, fingerprint))


def open_ledger(path):
    return sqlite3.connect(path.resolve().as_uri() + "?mode=rw", uri=True, timeout=10)


def read_authority(db, public_key, fingerprint):
    enrolled = normalize_key(public_key, fingerprint)
    rows = db.execute("SELECT identity, public_key, fingerprint FROM authority").fetchall()
    if len(rows) != 1 or not is_hex(rows[0][0]) or rows[0][1:] != (enrolled, fingerprint):
        raise Rejected("Ledger enrollment differs from the reviewed owner identity.")
    return rows[0][0], enrolled


def issue(path, context, evidence, public_key, fingerprint, now=None):
    validate_context(context)
    now = int(time.time()) if now is None else now
    with closing(open_ledger(path)) as db, db:
        authority, key = read_authority(db, public_key, fingerprint)
        require_compatibility(context, evidence, key)
        nonce = secrets.token_hex(32)
        raw = canonical({
            "schema": 1, "repository": REPOSITORY, "authority": authority,
            "fingerprint": fingerprint, "nonce": nonce, "issued": now,
            "expires": now + APPROVAL_SECONDS, "context": context,
        })
        db.execute("INSERT INTO requests VALUES (?, ?, 'issued')", (nonce, raw))
    return raw


def reserve(path, context, evidence, raw, signature, public_key, fingerprint, now=None, *, promotion=None):
    validate_context(context)
    document = parse_document(raw)
    nonce = document.get("nonce")
    if not is_hex(nonce):
        raise Rejected("Invalid approval nonce.")
    with closing(open_ledger(path)) as db, db:
        authority, key = read_authority(db, public_key, fingerprint)
        if document.get("authority") != authority or document.get("fingerprint") != fingerprint:
            raise Rejected("Approval was issued by a different authority or owner identity.")
        verify_signature(raw, signature, key, APPROVAL_NAMESPACE)
        context_changed = document.get("context") != context
        if not context_changed:
            require_compatibility(context, evidence, key)
        db.execute("BEGIN IMMEDIATE")
        now = int(time.time()) if now is None else now
        row = db.execute("SELECT document, status FROM requests WHERE nonce = ?", (nonce,)).fetchone()
        if row != (raw, "issued"):
            raise Rejected("Approval was never issued here, was invalidated, or was already reserved.")
        if context_changed:
            db.execute("UPDATE requests SET status = 'invalidated' WHERE nonce = ?", (nonce,))
            db.commit()
            raise Rejected("Approval was invalidated because the current operation inputs changed.")
        if not document["issued"] <= now < document["expires"]:
            raise Rejected("Approval is outside its validity period.")
        if promotion is not None and hashlib.sha256(promotion).hexdigest() != context["payload"]:
            raise Rejected("Promotion journal payload differs from the approved operation.")
        try:
            db.execute("INSERT INTO reservations VALUES (?, ?, ?, ?)",
                       (context["operation"], context["source"], nonce, now))
            if promotion is not None:
                db.execute("INSERT INTO promotion_attempts (nonce, payload) VALUES (?, ?)", (nonce, promotion))
        except sqlite3.IntegrityError as error:
            raise Rejected("This operation and source was already reserved or a promotion needs reconciliation.") from error
        db.execute("UPDATE requests SET status = 'reserved' WHERE nonce = ?", (nonce,))
    return {"status": "reserved", "nonce": nonce, "operation": context["operation"], "source": context["source"]}


def invalidate(path, nonce, public_key, fingerprint):
    if not is_hex(nonce):
        raise Rejected("Invalid approval nonce.")
    with closing(open_ledger(path)) as db, db:
        read_authority(db, public_key, fingerprint)
        changed = db.execute("UPDATE requests SET status = 'invalidated' WHERE nonce = ? AND status = 'issued'",
                             (nonce,))
        if changed.rowcount != 1:
            raise Rejected("Only an issued approval can be invalidated.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ledger", type=Path)
    subparsers = parser.add_subparsers(dest="command", required=True)
    init = subparsers.add_parser("enroll")
    init.add_argument("--confirm-fingerprint", required=True)
    new = subparsers.add_parser("issue")
    new.add_argument("context", type=Path)
    new.add_argument("output", type=Path)
    consume = subparsers.add_parser("reserve")
    for field in ("context", "request", "signature"):
        consume.add_argument(field, type=Path)
    for command in (new, consume):
        command.add_argument("--compatibility", type=Path, required=True)
        command.add_argument("--compatibility-signature", type=Path, required=True)
    revoke = subparsers.add_parser("invalidate")
    revoke.add_argument("nonce")
    prepare = subparsers.add_parser("compatibility-statement")
    for field in ("snapshot", "receipts", "output"):
        prepare.add_argument(field, type=Path)
    inspect = subparsers.add_parser("verify-compatibility")
    for field in ("snapshot", "statement", "signature"):
        inspect.add_argument(field, type=Path)
    snapshot = subparsers.add_parser("snapshot")
    snapshot.add_argument("request", type=Path)
    snapshot.add_argument("output", type=Path)
    payload = subparsers.add_parser("promotion-payload")
    payload.add_argument("request", type=Path)
    payload.add_argument("pull_request", type=int)
    payload.add_argument("output", type=Path)
    assemble = subparsers.add_parser("prepare-context")
    for field in ("request", "signing", "verification", "payload", "compatibility", "signature", "output"):
        assemble.add_argument(field, type=Path)
    args = parser.parse_args()
    try:
        policy = json.loads(Path(__file__).with_name("release_policy.json").read_bytes())
        fingerprint = policy["OwnerApprovalFingerprint"]
        public_key = normalize_key(policy["OwnerApprovalPublicKey"], fingerprint)
        if args.command in {"enroll", "issue", "reserve", "invalidate"} and args.ledger is None:
            raise Rejected("Select the single owner-controlled ledger with --ledger.")
        if args.command == "enroll":
            if args.confirm_fingerprint != fingerprint:
                raise Rejected("Confirm the reviewed owner fingerprint before enrollment.")
            init_ledger(args.ledger, public_key, fingerprint)
        elif args.command == "issue":
            context = parse_document(read_limited(args.context))
            evidence = (read_limited(args.compatibility), read_limited(args.compatibility_signature))
            with args.output.open("xb") as output:
                output.write(issue(args.ledger, context, evidence, public_key, fingerprint))
        elif args.command == "reserve":
            evidence = (read_limited(args.compatibility), read_limited(args.compatibility_signature))
            result = reserve(args.ledger, parse_document(read_limited(args.context)), evidence,
                             read_limited(args.request), read_limited(args.signature), public_key, fingerprint)
            print(json.dumps(result))
        elif args.command == "invalidate":
            invalidate(args.ledger, args.nonce, public_key, fingerprint)
        elif args.command == "compatibility-statement":
            snapshot = parse_document(read_limited(args.snapshot))
            receipts = parse_document(read_limited(args.receipts))
            raw = canonical(compatibility_statement(snapshot, receipts))
            write_new(args.output, raw)
        elif args.command == "verify-compatibility":
            print(verify_compatibility(parse_document(read_limited(args.snapshot)), read_limited(args.statement),
                                       read_limited(args.signature), public_key))
        elif args.command == "snapshot":
            write_new(args.output, canonical(snapshot_from_request(json.loads(read_limited(args.request)))))
        elif args.command == "promotion-payload":
            request = json.loads(read_limited(args.request))
            write_new(args.output, canonical(promotion_payload(request, args.pull_request)))
        else:
            context = prepare_context(
                json.loads(read_limited(args.request)), read_limited(args.signing), read_limited(args.verification),
                read_limited(args.payload), (read_limited(args.compatibility), read_limited(args.signature)), public_key,
                policy["ApprovedAndroidSignerSha256"],
            )
            write_new(args.output, canonical(context))
    except (ValueError, KeyError, TypeError, AttributeError, OSError, OverflowError, RecursionError,
            sqlite3.Error, subprocess.SubprocessError) as error:
        print(f"BLOCKED — {error}" if isinstance(error, Rejected) else "BLOCKED — Could not read, validate or persist approval evidence.")
        return 3
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
