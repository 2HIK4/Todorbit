<img src="assets/app_icon.png" alt="" width="72">

# Todorbit

Todorbit is a free, open-source, local-first planner for **Windows** and **Android**. Use it to organize tasks and fixed events, build habits, work toward goals, and see where your time went. A task's planned day, deadline, and recorded work stay separate inside a local SQLite database—without mandatory cloud accounts, telemetry, or subscriptions.

[Download 1.0.20](https://github.com/2HIK4/Todorbit/releases/tag/v1.0.20) · [Official website](https://2hik4.github.io/Todorbit/) · [Smart Import guide](docs/import-protocol/AI-GUIDE.md) · [Reddit community](https://www.reddit.com/r/Todorbit/) · [Installation & recovery](docs/INSTALLATION.md) · [Feature catalogue](docs/FEATURES.md)

**Current public release:** Todorbit **1.0.20**. Windows packages are unsigned (Windows 11 is the primary desktop test platform; Windows 10 testing is limited). Android APKs require Android 8.0 or later on ARM64 or x86-64.

![Todorbit Today on Windows with a sidebar, planning controls, and a list of fictional tasks](docs/screenshots/todorbit-today-redesign.png)

*Windows Today workspace, captured from the running app using an isolated profile with fictional records. See [Open-Source Evidence](docs/OPEN_SOURCE_EVIDENCE.md) for capture methods and verification status.*

## What you can do

- **Plan and organize tasks.** Create and complete tasks with statuses and priorities. Organize with categories, nested projects, subtasks, named checklists, dependencies, recurring step plans, and templates. Review Today, Inbox, and Upcoming, sort and filter lists, save views where supported, search tasks and events (`Ctrl+K`), and recover items from Archive or Trash.
- **Schedule work and fixed events.** Keep deadlines, planned days, work sessions, and recurring calendar events separate. On Windows, use the Day, Week, and Month calendar with drag, resize, zoom, and undo (`Ctrl+Z`). On Android, browse the touch agenda. Preview Smart Reschedule changes before applying them ([Calendar guide](docs/INTERACTIVE_CALENDAR.md)).
- **Smart Import 2.0 (AI-assisted `.todorbit` plans).** Ask an external AI assistant to export a study or project plan as a `.todorbit` file, then preview and apply it safely:
  - Supports `.todorbit` **v2** (up to `10,000` items, `40,000` references, `8 MiB`) and full **v1** backward compatibility (`250` items / `1 MiB`).
  - **Windows global drag-and-drop** with an immediate drop overlay, filename feedback, and reliable preview opening.
  - **List & Calendar previews** clearly distinguishing incoming proposed items (styled with your customizable **Information** theme color) from subdued gray existing records, with inline conflict resolution.
  - Supports **multiple titled HTTP(S) resource links**, **recurring tasks and events**, `allDay` events, icons, colors, reminders, checklists, and dependencies.
  - **Safe reimport & rollback:** reimporting an updated plan automatically reuses prior categories/projects and skips already-imported live tasks/events (add-new-only); **Import history & rollback** and **Remove previous import** let you selectively move imported items to Trash while protecting modified and completed items by default.
  - Canonical authoring docs: [AI-GUIDE.md](docs/import-protocol/AI-GUIDE.md) · [SPECIFICATION.md](docs/import-protocol/SPECIFICATION.md) · [Schemas & examples](docs/import-protocol/README.md) · [Copyable AI instructions](docs/import-protocol/AI-INSTRUCTIONS.txt)
- **Track focus and progress.** Log work manually or with Stopwatch, Countdown, and Pomodoro timers. Use the Windows mini timer, record habit check-ins and streaks, set measurable goals and milestones, and review local reports up to 366 days.
- **Bring related material and reminders together.** Attach managed files, link resources, accept files into the Android Shared Inbox, and set reminders and alarms. Windows (`TodorbitWidget.exe`) and Android (`RemoteViews`) both offer Tasks and Calendar widgets.
- **Make the workspace your own.** Switch dark and light themes (`Graphite Neutral Silver`, `Violet`, `Amber`, `Sage`, `Beta 27 Teal`, `Dusk`, `Ocean`, `Light`), customize colors including the **Information** token in **Customize Theme**, transfer supported preferences, and manage Windows shortcut presets and spell highlighting.
- **Keep control of your data.** Use automatic and manual local `VACUUM INTO` backups, reviewed restores with automatic *Before Restore* snapshots, and separate Windows portable profiles. Optional Google Drive backups and Standard or Private Encrypted Sync are available in configured builds ([Privacy](docs/PRIVACY.md) · [Sync guide](docs/GOOGLE_DRIVE_SYNC.md)).

The [feature catalogue](docs/FEATURES.md) documents 53 end-user capabilities across 15 areas, with platform differences, release status, and verification evidence.

## Install and update

| Platform | Public package | What to know |
| --- | --- | --- |
| Windows x64 | Installer (`setup.exe`) or Portable ZIP | Extract the entire ZIP before running `Todorbit.exe`. Moving a portable folder selects a separate local profile. |
| Android 8.0+ | Universal, ARM64, or x86-64 APK | Direct installation from GitHub. In-place updates require the same signing key. |

Download from [Todorbit 1.0.20](https://github.com/2HIK4/Todorbit/releases/tag/v1.0.20), verify the published SHA-256 checksum (`Todorbit-1.0.20-SHA256SUMS.txt` / `ANDROID-SHA256SUMS.txt`), and export a local backup from **Settings > Backups & Cloud** before upgrading. Existing `1.0.19` and Beta 31+ installs can also check **Settings > Software Updates**. See [Installation & recovery](docs/INSTALLATION.md) and [Platform support](docs/PLATFORM_SUPPORT.md).

## Building & Contributing

See [Contributing](CONTRIBUTING.md), [Architecture](docs/ARCHITECTURE.md), [Architecture Map](docs/ARCHITECTURE_MAP.md), and the [Todorbit Developer Automation Toolkit](docs/DEVELOPER_AUTOMATION_TOOLKIT.md) (`.\dev doctor`, `.\dev verify changed`, `.\dev app list`).

- **Prerequisites:** Flutter `3.47.7` (Dart `3.13.5`), Visual Studio 2022 (C++ desktop), .NET 10 SDK (for `experiments/widget-shell-probe/`), JDK 21 & Android SDK API 36 (for Android).
- **Disclosures:** Windows binaries are unsigned. Google Drive OAuth verification and trademark review remain open ([docs/NAMING_REVIEW.md](docs/NAMING_REVIEW.md)).
