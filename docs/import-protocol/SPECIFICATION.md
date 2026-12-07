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

| Collection | Required per item, in addition to id | Optional per item |
| --- | --- | --- |
| categories | title | |
| projects | title, categoryId | |
| tasks | title | notes, status, priority, scheduledDay, deadline, estimateMinutes, remainingMinutes, schedulingLocked, parentId, categoryId, projectId, dependsOn, sourceId |
| checklists | title, taskId | |
| checklistItems | title, taskId | groupId, done |
| events | title, startsAt, endsAt | notes, location, categoryId, projectId, sourceId |
| sessions | taskId, startsAt, endsAt | sourceId |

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

The bundled runtime first caps the raw UTF-8 input at 1 MiB. It rejects
invalid encoding, unpaired surrogates, duplicate decoded object keys,
control characters other than tab, LF and CR in accepted text, truncated
JSON, unrelated envelopes and unknown properties. JSON admission caps
nesting at eight value levels and counts at most 20,000 JSON values.
The document has at most 250 items total, 1,000 local references total,
64 characters per local identifier, and 16,000 UTF-16 code units per
text value. The normalized record must also fit the internal 1 MiB cap.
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

Files can propose only creation. Recurrence, all-day import, tags,
attachments, actual time, reminder instructions, task levels deeper
than one subtask, code, paths, application settings and edits/deletes of
existing planner content are outside v1. There is no whole-import Undo.
Use Todorbit's draft Undo/Redo while reviewing. Existing planner items
can contribute to conflict checks but stay read-only. The application
performs a fresh plan review under the write transaction after explicit
confirmation.

## Compatibility

Readers dispatch by the exact format and integer version. Other versions
stop with a compatibility message. The closed v1 shapes remain stable,
including defaults and meanings. New wire fields or changes to field
semantics require a new version with an independent schema and examples.
Future readers may retain exact v1 support. Application, normalized draft,
SQLite and Sync version numbers are separate. Use the schema shipped
with the installed application's tag or the offline copy bundled with it.

See [the schema](schemas/todorbit-import-v1.schema.json),
[the AI guide](AI-GUIDE.md), and [examples and validation](README.md).
