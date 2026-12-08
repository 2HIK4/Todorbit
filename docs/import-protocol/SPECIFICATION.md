# Todorbit Smart Import protocol (v1 and v2)

V1 and V2 are single UTF-8 JSON objects in a file ending in `.todorbit`. The
required format identifier is `"todorbit-import"` and `version` is `1` or `2`.
The optional media type is `application/vnd.todorbit.import+json`. An optional
leading UTF-8 BOM is accepted. Save examples without a BOM.

The companion JSON Schemas use Draft 2020-12:
- `urn:todorbit:import:v2` ([todorbit-import-v2.schema.json](schemas/todorbit-import-v2.schema.json)) — up to `10,000` items, `40,000` references, `8 MiB` UTF-8 JSON; adds `resources` (HTTP/HTTPS titled URLs on tasks and subtasks), `recurrence`, `allDay` events, `icon`, `color`, `sequence`, and `reminderMinutes`.
- `urn:todorbit:import:v1` ([todorbit-import-v1.schema.json](schemas/todorbit-import-v1.schema.json)) — up to `250` items, `1,000` references, `1 MiB` UTF-8 JSON; preserved unchanged for backward compatibility.

Validate with local references and enable `date` and `date-time` format checks.
Apply needs application validation as well.

## Import History and Rollback

- Committed imports record device-local provenance in `smart_import_receipts` (draft ID, plan digest, source digest, committed timestamp, and created record IDs + initial revisions).
- **Import history & rollback** previews exact matches, modified items, completed tasks, and active timer conflicts before moving selected items to Trash in a single transaction. Modified and completed items are protected by default unless explicitly confirmed.
- **Remove previous import** accepts the original `.todorbit` file when receipts are unavailable, routes to receipt-backed rollback if a matching `sourceDigest` exists, and otherwise requires conservative multi-attribute matching (never removing unrelated items solely by title).

## Document and collections

Required document properties are format, version, and title. Optional
properties are description, source and the collections below. Omitted
collections are empty. Supply at least one task or event. Source metadata
may contain name, id, url and timeZone. It is provenance only. Use an
absolute HTTPS URL with a host and no credentials. Time zone text does not
change how offsets or civil dates are interpreted.

| Collection | Required per item, in addition to id | v1 optional per item | Additional v2 optional per item |
| --- | --- | --- | --- |
| categories | title | — | icon |
| projects | title, categoryId | — | icon, color |
| tasks | title | notes, status, priority, scheduledDay, deadline, estimateMinutes, remainingMinutes, schedulingLocked, parentId, categoryId, projectId, dependsOn, sourceId | resources, recurrence, icon, sequence, reminderMinutes |
| checklists | title, taskId | — | — |
| checklistItems | title, taskId | groupId, done | — |
| events | title, startsAt, endsAt | notes, location, categoryId, projectId, sourceId | allDay, recurrence, icon, color, reminderMinutes |
| sessions | taskId, startsAt, endsAt | sourceId | — |

### v2-only fields and constraints

- **resources** (tasks and subtasks): array of up to `50` `{ "title": "...", "url": "https://..." }` objects. Only `http://` and `https://` URLs with a valid host are accepted (`file://`, `javascript:`, `data:`, and local filesystem paths are rejected).
- **recurrence** (tasks and events): `{ "kind": "daily|weekly|weekdays|monthly|yearly|afterCompletion", "interval": 1, "weekdays": [1..7], "endDate": "YYYY-MM-DD", "maxOccurrences": N }`. Task recurrence requires `scheduledDay` and `status: "notStarted"`; `afterCompletion` applies to tasks only.
- **allDay** (events): boolean. When `true`, `startsAt` and `endsAt` accept `YYYY-MM-DD` civil dates (with exclusive end date) or explicit RFC 3339 timestamps.
- **icon** (categories, projects, tasks, events): curated Todorbit icon key string.
- **color** (projects, events): `#RRGGBB` hex color string.
- **sequence** (tasks): non-negative integer for explicit ordering within a parent or group.
- **reminderMinutes** (tasks, events): non-negative integer (`0..525600`) minutes before the scheduled time.

### Add-new-only reimport semantics

- When opening a `.todorbit` file on a device with prior Smart Import receipts, verified prior categories and projects are reused automatically, and previously imported live tasks and events are skipped automatically so only new additions are proposed.
- Reworded or regenerated items without matching prior receipt identities continue to surface duplicate warnings in the preview.

IDs are case-sensitive ASCII matching [A-Za-z0-9][A-Za-z0-9_-]{0,63}
and must be globally unique across collections. Every relationship names
a local item of the required kind. Projects require a category. When a
task or event specifies both a category and a project, the category must
match the project's category. A task can have one top-level parent.
Dependencies are a list of unique local task IDs and must be acyclic.
Checklist groups belong to a task. Set groupId on an item to put it in
that task's named group or omit it for an ungrouped item. Checklist groups
and items preserve their relative manual order after Apply. Other array
ordering supplies draft order and live views use their own sorting.

## Field meanings

- Title is required and nonblank on the document and each non-session
  item. Notes and event location default to empty strings. Unicode
  text and line breaks in notes are supported.
- Task status is notStarted (default), inProgress, waiting, onHold,
  completed or cancelled. Priority defaults to 0 and can be 0 through 3.
  A new checklist item defaults to done=false. Completed status enters
  planner bookkeeping at Apply. V1 has no historical completion timestamp.
- estimateMinutes is a positive integer. remainingMinutes is a
  nonnegative integer. Both cap at 2147483647. Integer properties use
  JSON integer literals. schedulingLocked defaults to false.
- scheduledDay and deadline are real Gregorian dates in YYYY-MM-DD
  from 0001 through 9999. Planned days and deadlines stay distinct
  from timed work.
- startsAt and endsAt use uppercase T and Z or an explicit signed
  HH:MM offset. Seconds are required and at most six fractional digits
  are supported. Reject -00:00 and leap seconds. End must follow start.
  Each interval is converted to UTC. Events are timed. Work sessions
  require an open task and represent planned work. Past sessions can
  trigger an elapsed-session warning.
- Optional sourceId on a task, event or session is inert text for source
  comparison. Source metadata and local IDs stay with the draft or
  receipt identity as needed. They grant no access to live records.

## Validation and limits

The bundled runtime caps the input stream at **8 MiB** and applies a **1 MiB**
limit to v1 after reading the version. It rejects
invalid encoding, unpaired surrogates, duplicate decoded object keys,
control characters other than tab, LF and CR in accepted text, truncated
JSON, unrelated envelopes and unknown properties. JSON admission caps
nesting at ten value levels and counts at most **300,000** JSON values for either version.
- **v2 limits**: at most `10,000` items total, `40,000` local references total, `50` resources per task/subtask, `64` characters per local identifier, and `16,000` UTF-16 code units per text value.
- **v1 limits**: at most `250` items total, `1,000` local references total, `64` characters per local identifier, and `16,000` UTF-16 code units per text value, with the normalized record capped at `1 MiB`.
The schema can express per-value and per-collection constraints. These
aggregate, identity and semantic limits are enforced by the application.

A valid envelope with repairable row problems can open the draft with
blocking diagnostics. Examples include missing required row fields,
explicit nulls on known row properties, duplicate IDs, unavailable
references, cycles, invalid days, and bad intervals. Correct or exclude
the affected proposed item before Apply. The schema rejects invalid
types, explicit nulls and missing required fields even when the preview
can recover the row. Unsupported properties, missing or uninterpretable
envelopes, unrepresentable values and over-limit files stop before
opening or replacing a draft.

### Unsupported features (outside v1 and v2)

Files can propose creation only. The following are explicitly **unsupported** and must not be generated:
- Edits or deletions of existing planner records
- Task nesting deeper than one subtask level (`parentId` on a subtask)
- Tags, managed local file attachments, `file://`/`javascript:`/`data:` URLs, or machine-local paths
- Habits, goals, active timers, actual recorded work logs, or application settings

There is no whole-import Undo; use Todorbit's draft Undo/Redo while reviewing, or **Import history & rollback** / **Remove previous import** after Apply. Existing planner items can contribute to conflict checks but stay read-only. The application performs a fresh plan review under the write transaction after explicit confirmation.

## Compatibility

Readers dispatch by the exact format and integer version (`1` or `2`). Other versions
stop with a compatibility message. The closed v1 shapes remain stable,
including defaults and meanings, and v2 preserves full v1 compatibility.
Application, normalized draft, SQLite and Sync version numbers are separate. Use the schema shipped
with the installed application's tag or the offline copy bundled with it.

See [the v2 schema](schemas/todorbit-import-v2.schema.json),
[the v1 schema](schemas/todorbit-import-v1.schema.json),
[the AI guide](AI-GUIDE.md), and [examples and validation](README.md).
