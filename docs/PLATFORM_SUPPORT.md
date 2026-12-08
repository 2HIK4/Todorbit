# Todorbit platform support

> Stable 1.0.20 supports Smart Import v1 and v2 on Windows and Android. Historical Beta 31 details follow. For the current Stable release, see [Installation and recovery](INSTALLATION.md) and [Software Updates](https://github.com/2HIK4/Todorbit/blob/v1.0.20/docs/SOFTWARE_UPDATES.md).


This matrix describes [Experimental Beta 31][release] (build 54, SQLite schema
30, Sync wire schema 29). The [feature catalogue](FEATURES.md) links to the released source and tests
for each capability. See [Install Todorbit](INSTALLATION.md) for packages,
checksums, and upgrade instructions.

| Capability | Windows x64 | Android 8.0+ (ARM64 or x86-64) |
| --- | --- | --- |
| [Smart Import](import-protocol/AI-GUIDE.md) | Enabled in the published installer and portable build. Use Explorer or the in-app picker. | Enabled in the published GitHub APKs. Use a compatible file app or the in-app picker. |
| Offline planner | Tasks, projects, built-in and custom views, recurrence, templates, habits, goals, focus timers, work logs, and reports. | Shared planner in touch-oriented screens. The task menu can duplicate core fields. |
| Calendar and Smart Reschedule | Day, Week, and Month calendar views. Day and Week have a time grid with drag, resize, zoom, and undo. Preview and approve rescheduling changes. | Day, Week, and Month selection with a touch agenda and shared Smart Reschedule review. |
| Keyboard shortcuts | Embedded Hotkeys editor with presets and conflict checks. | Touch-oriented navigation. |
| Themes and appearance | System, Light, and Dark modes, color presets, theme JSON, text/density settings, and native widget customization. | System, Light, and Dark modes, color presets, theme JSON, and touch layout settings. Launcher widget appearance follows supported system settings. |
| Attachments and links | Managed attachments and external file, folder, and web links. External paths are device-local. | Managed attachments and web links. Files shared from compatible Android apps can go to the Shared Files Inbox. |
| Widgets | Explorer-hosted Tasks and Calendar widgets with layout, styling, keyboard navigation, and a shared background companion. | Home-screen Tasks and Calendar widgets with cached date browsing and app-mediated task actions. Behavior varies by launcher. |
| Reminders and alarms | Local notifications and native alarms through the background companion. | Local notifications and alarms subject to notification and exact-alarm permissions and battery policies. |
| Local backups and portability | SQLite snapshot export/import, reviewed restore, selective settings transfer, and a portable ZIP. | SQLite snapshot export/import and settings transfer through the Android file picker. The active profile uses app-private storage. |
| App Lock | Optional PIN to hide the app and widget content. | Optional PIN. Supported devices can use Android biometric unlock from API 28 and device credentials from API 30. |
| Google Drive backup | Optional experimental encrypted snapshots. Recovery needs the backup passphrase. | Same format and recovery requirements. Google authorization requires a supported device and account. |
| Google Drive Sync | Optional experimental Standard or Private Encrypted Sync. The companion provides background opportunities while running. | Same modes. Android schedules background opportunities subject to device policy. |
| Software updates | GitHub release discovery, SHA-256 checks, and installer or portable update handoff. | GitHub APK discovery and ABI, package, version, and signing certificate verification before Android’s install handoff. |

Windows 11 is the primary desktop test platform. Windows 10 acceptance is
limited. The Windows packages are unsigned. Android builds are distributed
as signed GitHub APKs. Google Play publishing is separate. Windows ARM64
native packages, 32-bit Android packages, and iOS, macOS, Linux, and web app
distribution are outside the current support scope.

The planner works offline without a Todorbit account. Local SQLite and local
snapshots are plaintext unless protected by the operating system. App Lock
hides planner content in the interface. Optional Drive backup and Sync require
an enabled build and Google authorization. Standard Sync uses readable JSON.
Private Encrypted Sync encrypts data on the device and has its own recovery
credentials. [Privacy](PRIVACY.md) · [Drive Sync][sync] · [Drive backup](GOOGLE_DRIVE_BACKUP.md)

The [Beta 31 verification record][receipt] identifies the package provenance,
Windows Sandbox acceptance, signed Android 16 KiB upgrade, and live mixed-version
Standard and Private Drive Sync. Physical Android smoke and profiling and
elevated Windows GPU/composition capture remain in [deferred verification][backlog].

[release]: https://github.com/2HIK4/Todorbit/releases/tag/v1.0.19-beta.31
[sync]: https://github.com/2HIK4/Todorbit/blob/253f4ed560018bfbb9acc9f1e110c823c77041d1/docs/GOOGLE_DRIVE_SYNC.md
[receipt]: https://github.com/2HIK4/Todorbit/blob/feature/todorbit-beta27-refinement/docs/TODORBIT_BETA_31_CANDIDATE.md
[backlog]: https://github.com/2HIK4/Todorbit/blob/feature/todorbit-beta27-refinement/docs/DEFERRED_VERIFICATION.md
