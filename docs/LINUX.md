# Todorbit Linux desktop

The Linux Experimental candidate targets **Ubuntu 24.04 LTS on x86-64
(amd64)** with a graphical desktop and D-Bus session. The candidate is built
from the same Flutter project and SQLite schema as Windows and Android.
Public Beta 30 contains Windows and Android assets. The Linux branch
packages use the current source version for verification. The next shared
Experimental version will be assigned at integration.

## Compatibility

| Area | Linux candidate |
| --- | --- |
| Planner | The shared desktop workspace provides Today, task lists, Calendar, projects, categories, saved views, search, hotkeys and themes. Task details, dependencies, subtasks, checklists, scheduling and timers use the shared controller and repository. |
| Local storage | SQLite, migrations, backup snapshots, settings and attachments use the existing profile layout and data formats. Default data lives in `~/.local/share/TodoPilot` or an absolute `$XDG_DATA_HOME/TodoPilot`. Settings that must travel with a profile stay with the data and backup services. |
| GTK desktop | Native minimize, maximize and close, D-Bus single instance per desktop session, and restored window size and maximized state. GTK and Flutter follow compositor scaling. Window placement belongs to the compositor, including on Wayland. |
| Files | GTK pickers support local SQLite snapshots, settings and theme JSON, and file or folder links on this machine. File opening uses desktop handlers and the Flutter clipboard remains available. File-manager drop and double-click association for backups are outside this edition. Start a restore from Settings so the app can verify the snapshot and stage recovery. |
| App Lock | The shared PIN and inactivity lock apply. OS biometrics are unavailable on Linux. App Lock protects access through the planner interface. Use OS account permissions and disk encryption for data at rest. |
| Google Drive | Candidate packages ship with Drive disabled. An authorized build can use the existing localhost OAuth flow, profile-keyed libsecret storage, synced format and Standard or Private recovery. Foreground Sync, native keyring behavior, restart and cross-device exchange require Linux-specific acceptance before enabling Drive. |
| Platform features | Desktop widgets, the tray companion, scheduled notifications, alarms, launch on login, background Sync, and in-app Linux updates are outside this edition. Existing reminder rules are preserved when editing records. Use your package manager for updates. |

The native runner uses GTK 3 and the existing Flutter Linux engine. The locked `flutter_secure_storage_linux` plugin uses libsecret over D-Bus.
`url_launcher_linux` uses the desktop opener. Drift and the bundled SQLite
native asset use the existing repository and schema. Android jobs and native
channels, the Win32 runner, the .NET companion, and the PowerShell updater
remain specific to their existing platforms. The Windows and Android SQLite
snapshot formats are shared. Linked absolute paths may need to be linked again
on a different device.

Window-only state lives in `$XDG_STATE_HOME/todorbit/window.ini` or
`~/.local/state/todorbit/window.ini`. There is currently no separate Todorbit
cache or configuration directory. Isolate Linux testing with fresh absolute
XDG roots and a private D-Bus session. Leave personal profiles and existing
Drive test workspaces outside verification.

## Build from source

Use Ubuntu 24.04 x86-64, Flutter **3.47.7 stable**, Dart **3.13.5** (bundled
with Flutter), Python 3 and PowerShell 7 (`pwsh`). With Flutter and PowerShell
on PATH, build and package the committed candidate.

```bash
sudo apt-get install clang cmake ninja-build pkg-config libgtk-3-dev \
  libsecret-1-dev liblzma-dev desktop-file-utils
pwsh -NoProfile -NonInteractive -File tools/dev/dev.ps1 linux build
pwsh -NoProfile -NonInteractive -File tools/dev/dev.ps1 linux package
```

The TDAT package route requires a clean committed beta checkout and uses the
tracked disabled Drive configuration. The bundle can run directly with
`./build/linux/x64/release/bundle/todorbit`. To iterate on uncommitted code
against disposable data, use Flutter directly from the same checkout.

```bash
flutter pub get --enforce-lockfile
profile="$(mktemp -d)"
XDG_DATA_HOME="$profile/data" XDG_CONFIG_HOME="$profile/config" \
  XDG_CACHE_HOME="$profile/cache" XDG_STATE_HOME="$profile/state" \
  dbus-run-session -- flutter run -d linux \
  --dart-define-from-file=config/google-drive.json
```

Ubuntu 24.04 is the initial packaging baseline. The `.deb` declares the
desktop and Secret Service client libraries so apt can resolve them.
AppImage, Flatpak, Snap, RPM, ARM64 and other distro baselines are deferred.

## Install and uninstall

Download the [verified candidate package and checksum](https://github.com/2HIK4/Todorbit/actions/runs/46915909624/artifacts/15623009374)
for native acceptance. After approved publication, use the matching assets
from the [GitHub prerelease](https://github.com/2HIK4/Todorbit/releases).
Run the following in their directory. Each wildcard should match one file.

```bash
sha256sum --check Todorbit-*-LINUX-SHA256SUMS.txt
sudo apt install ./Todorbit-*-linux-amd64.deb
todorbit
sudo apt remove todorbit
```

Launch from the applications menu or run `todorbit`. Close the app and export
a local snapshot before changing versions. Uninstall leaves the user's
database, settings and exported backups in place.

If the launcher fails, run `todorbit` in a terminal and include the redacted
error, distro, desktop environment, display server and scale in a
[bug report](https://github.com/2HIK4/Todorbit/issues/new/choose).
If an existing resource fails to open, check the path and its default desktop
handler. A locally exported SQLite file contains task data. Keep it private.

## Verification and release acceptance

The [Linux candidate workflow](https://github.com/2HIK4/Todorbit/actions/workflows/linux-ci.yml)
runs on Ubuntu because the local Windows development host has no WSL.
It builds with the locked SDK and dependencies, stages the Debian package and runs
the installed binary in isolated Xvfb/X11 with Mesa Softpipe. This keeps
the smoke check independent of the LLVMpipe process-exit crash observed on
the hosted runner. Native GPU and default-driver behavior require the
acceptance below. The workflow uploads the candidate package,
SHA-256, provenance and an installed-app receipt after its checks pass. Its
diagnostics archive contains screenshots and bounded logs. To reproduce the
installed-app check on a disposable Ubuntu host, use TDAT.

```bash
sudo apt-get install xvfb xauth openbox xdotool scrot sqlite3 dbus-x11
pwsh -NoProfile -NonInteractive -File tools/dev/dev.ps1 linux verify
```

Before publication, validate the exact artifact with a native Ubuntu graphical
session, preferably GNOME Wayland and an X11 session. Launch with a disposable
profile. Run the same command again with the same profile to verify restart.

```bash
profile="$(mktemp -d)"
env XDG_DATA_HOME="$profile/data" XDG_CONFIG_HOME="$profile/config" \
  XDG_CACHE_HOME="$profile/cache" XDG_STATE_HOME="$profile/state" \
  dbus-run-session -- todorbit
```

Create and edit a task, restart and reopen it, exercise Calendar navigation and
drag/resize, resize the window at 100% and scaled DPI, and check operation by
keyboard. Export a snapshot and settings through the GTK picker. Cancel once,
then import a verified snapshot into the disposable profile, accept the restart,
and verify the restored task and the Before Restore backup. Enable PIN App Lock
and confirm lock on restart. Compare the installed artifact SHA-256 and report
the OS, desktop, display server and results.

Use an owner-approved OAuth desktop configuration and a fresh nonproduction
Google account and workspace for any enabled Drive candidate. Confirm browser
handoff and loopback callback, missing/locked Secret Service failure, persisted
credentials after restart, Standard exchange with another platform and Private
recovery with a recovery code. Use the existing protocol and account scopes.
Pair enabled artifacts with this evidence before considering cloud availability.

## Release notes draft

Todorbit's first Linux Experimental build brings the desktop planner to Ubuntu
24.04 x86-64. It includes the task workspace, Calendar, projects, saved views,
hotkeys, themes and local SQLite backup tools. The Debian package installs a
desktop launcher and keeps data in your user profile. Google Drive, desktop
widgets, scheduled reminders and background execution are unavailable in
this package. See the installation guide for the verified checksum and how
to remove the package without removing your data.

## Community copy for approved publication

**Reply to the original request**

> Thanks for asking about Linux support. The first Todorbit Linux Experimental
> build is available for Ubuntu 24.04 x86-64. It includes the desktop planner
> and local backups. I’d be glad to hear how it runs on your desktop. The
> release notes and verified .deb are on the GitHub release page.

**Short announcement**

> I started Todorbit to plan university work and personal projects. After a
> request for Linux support, I’ve released a first Experimental build for
> Ubuntu 24.04 x86-64. It runs offline and includes tasks, Calendar, keyboard
> shortcuts, and local backups. Install the .deb from the GitHub prerelease.
> If you try it, I’d love to know which desktop and display server you used
> and what worked or got in your way.

**Developer announcement**

> Todorbit now has an Experimental Linux build for Ubuntu 24.04 x86-64. It
> uses the existing Flutter desktop workspace and SQLite schema, with a GTK
> runner for window behavior and file pickers. The Debian artifact includes
> its SHA-256. The repository's TDAT commands build it and check installation,
> launch and restart with a synthetic profile in CI. This package works
> offline. Google Drive, tray integration, widgets, and scheduled reminders
> are outside the first build. Reports with the desktop environment, X11 or
> Wayland, and display scale will help me test beyond the initial baseline.

After publication, add the exact release link and installation instructions
above to the chosen post. Reply directly in the original thread when its link
is available. Post one release thread in r/Todorbit, where relevant project
updates and constructive feedback fit the rules. An update on the existing
r/ShowYourApp thread fits its maker-post rules and avoids repeating the launch.
For r/linux, use a factual source-linked post only if the maintainer actively
participates in the community, meets its 10% self-promotion limit and can respond to comments. Reserve broader
posting until there is feedback or a materially different technical story.
The reviewed r/opensource rules exclude AI-generated post text.
Todorbit uses GitHub Issues for reproducible reports and r/Todorbit for
discussion. [r/opensource rules](https://www.reddit.com/r/opensource/about/rules.json)
The reviewed rules are [r/Todorbit](https://www.reddit.com/r/Todorbit/about/rules.json),
[r/ShowYourApp](https://www.reddit.com/r/ShowYourApp/about/rules.json) and
[r/linux](https://www.reddit.com/r/linux/about/rules.json).

Show the installed app with synthetic data. Suggested frames are Today with
a task selected and the Calendar week view at native desktop scale. A short
demo can create and edit a task, switch to Calendar, close, and reopen the
task. Label the distribution, display server and version in the caption.
