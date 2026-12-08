# Todorbit import format

Use the resources bundled with the enabled app or the files from its
release tag. Smart Import supports `.todorbit` v1 (up to 250 items) and
v2 (up to 10,000 items, recurrence, titled resource URLs, all-day events,
icons, colors, reminders, Import History, and selective rollback).

- [Protocol specification and capability matrix](SPECIFICATION.md)
- [v2 JSON Schema (Draft 2020-12)](schemas/todorbit-import-v2.schema.json)
- [v1 JSON Schema (Draft 2020-12)](schemas/todorbit-import-v1.schema.json)
- [AI generation guide](AI-GUIDE.md) and [copyable prompt](AI-INSTRUCTIONS.txt)

## Examples

The examples are self-contained, synthetic and create-only. Future
dates in the scheduling examples are intentional. Adjust dates in
the preview before using them for real planning.

| File | Shows |
| --- | --- |
| [Minimal](examples/minimal.todorbit) | One task (v1) |
| [v2 Features](examples/v2-features.todorbit) | Recurrence, titled resource URLs, all-day event, icons, colors, reminders (v2) |
| [Course](examples/course.todorbit) | Category, project, sections and lecture subtasks |
| [Checklists](examples/checklists.todorbit) | Named group, manual order, completion and an ungrouped item |
| [Dependencies](examples/dependencies.todorbit) | Local prerequisites, completed status and priority |
| [Study sessions](examples/study-sessions.todorbit) | Planned day, deadline and offset-based scheduled work |
| [Mixed](examples/mixed.todorbit) | Tasks, notes and a timed event |
| [Scheduled and unscheduled](examples/scheduled-and-unscheduled.todorbit) | Tasks with and without work sessions |
| [Unicode](examples/unicode.todorbit) | Arabic, Japanese, accented text and emoji |

## Validate locally

From a checkout of the [1.0.20 application source](https://github.com/2HIK4/Todorbit/tree/v1.0.20), run the repository check against the production adapter and domain planner with Dart. On Windows, resolve the Dart executable explicitly.

```text
dart run tools/validate_todorbit.dart docs/import-protocol/examples/minimal.todorbit
```

Run the [TDAT protocol and schema scopes](https://github.com/2HIK4/Todorbit/blob/v1.0.20/docs/SMART_IMPORT_VERIFICATION.md#commands-and-evidence)
for the official examples, independent schema checks and exact parser boundary fixtures.

The command performs offline draft validation. Existing planner conflicts,
profile bindings, receipts and Apply are checked by Todorbit. A separate
JSON Schema validator can check the structural contract with format
assertion enabled. The focused parser test compares the checked-in schema
with the app's supported-field inventory and checks the examples and
invalid fixtures. Published examples are valid only. See the
[deferred test manifest](https://github.com/2HIK4/Todorbit/blob/v1.0.20/docs/proposals/SMART_IMPORT_ARCHITECTURE.md)
for negative cases and release acceptance.
