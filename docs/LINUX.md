# Todorbit Linux desktop

The Todorbit Linux **Experimental Preview** targets **Ubuntu 24.04 LTS
on x86-64 (amd64)**. The candidate uses the same Flutter project and SQLite
schema as Windows and Android. Hosted installation and runtime checks passed.
Native desktop results are needed. The public Beta 30 release covers Windows
and Android. The next shared Experimental version will be assigned at
integration.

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
cache or configuration directory. Use fresh absolute XDG roots for testing.
Give automation its own D-Bus session and keep the desktop's existing session
bus for native acceptance. Leave personal profiles and Drive test workspaces
outside verification.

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

For the Experimental Preview, use the
[exact candidate download and install steps](#get-the-experimental-preview).
For an approved public release, get the matching `.deb` and Linux SHA-256
manifest from the [GitHub prerelease](https://github.com/2HIK4/Todorbit/releases)
and check the manifest before installing. To uninstall, run
`sudo apt remove todorbit`.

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

### Get the Experimental Preview

Sign in to GitHub and download the
[verified candidate ZIP](https://github.com/2HIK4/Todorbit/actions/runs/46915909624/artifacts/15623009374).
If the direct link does not open, use **Artifacts** on
[run 46915909624](https://github.com/2HIK4/Todorbit/actions/runs/46915909624)
and choose `linux-experimental-95f90d46799f6c2efd61e2ce2ef4b28963670222-1`.
The ZIP contains the Debian package, matching checksum manifest,
`provenance.json` and the hosted runtime `result.json`.
GitHub lists **December 16, 2026 at 15:36 UTC** as the expiration.
If the link expires or you cannot sign in, ask the maintainer for the same
verified archive. [GitHub artifact download requirements](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/download-workflow-artifacts).

Use a disposable Ubuntu 24.04 amd64 desktop or VM with no existing Todorbit
package or personal profile. Extract the archive, open a terminal in the
extracted directory and run the following. Continue only if the check prints
`OK`.

```bash
sha256sum --check Todorbit-1.0.19-beta.30-LINUX-SHA256SUMS.txt &&
  sudo apt install ./Todorbit-1.0.19-beta.30-linux-amd64.deb
```

The expected SHA-256 for the `.deb` is
`bbfa6bc3e7b3450df2ad457f6dff3a0e36359a84934886af019b2b3c4a371614`.
Check it against this guide if you receive the archive directly. This
Preview is identified by source `95f90d46799f6c2efd61e2ce2ef4b28963670222`.
The filename carries the source's beta stamp for testing.

### Native desktop acceptance

Use your usual Wayland or X11 desktop session. One session per tester is
enough. Reports from both are needed to cover both backends. Keep the
desktop session bus and default graphics driver. Use synthetic tasks.

1. Launch **Todorbit** from the applications menu. Check that **Today** and
   **Calendar** render and respond. Create a task named `Preview A` and edit
   its description.
2. Close the app from its title bar and reopen it. Confirm the saved task
   and description are still there.
3. Open **Settings > Backups & Cloud > Local Backups**. Open and cancel
   **Import SQLite**. Use **Export SQLite** to save a snapshot through the
   GTK picker and confirm the file exists.
4. Rename the task to `Preview B`. Use **Import SQLite** to choose the file
   you exported, then select **Apply replacement**. After Todorbit restarts,
   confirm `Preview A` is back and **Before restore** appears in backup history.
5. Open **Settings > Privacy & Data > Privacy and app lock**. Set a temporary
   6–12 digit PIN and turn on **Lock on every launch**. Close and reopen.
   Confirm an incorrect PIN is rejected and the correct PIN opens the planner.
6. After closing the menu-launched instance, run these commands from a
   terminal in the same graphical session. Unlock, then close using the
   title bar. Check for exit status 0 and that the window closes. Use the
   log if you see a failure.

```bash
printf 'Desktop=%s Session=%s\n' "$XDG_CURRENT_DESKTOP" "$XDG_SESSION_TYPE"
GDK_BACKEND="$XDG_SESSION_TYPE" todorbit > "$HOME/todorbit-preview.log" 2>&1
printf 'Todorbit exit status: %s\n' "$?"
```

For this command use a graphical login where `XDG_SESSION_TYPE` is
`wayland` or `x11`. Report any blocked step. Display scaling, accessibility
and other desktop environments are welcome as optional feedback. The
[first public Linux release gates](RELEASE.md#linux-experimental-candidate)
still apply.

### Tester feedback

Paste this in a [GitHub issue](https://github.com/2HIK4/Todorbit/issues/new/choose)
or send it to the maintainer. Include successful checks so there is a
record of working setups.

```text
Distro and version:
Architecture (e.g. amd64):
Desktop environment and version:
Graphics backend (Wayland or X11):
GPU/driver or VM (if known):
Package filename or SHA-256:
Install / launch / rendering / task persistence:
GTK picker / export and restore / PIN / shutdown:
Issue and steps to reproduce:
Expected result / actual result:
Exit status and redacted log excerpt (if relevant):
```

Use pass, fail or skipped for each check. Share screenshots only with
synthetic data. Keep PINs, databases, backup files and personal paths private.

### Preview limitations

The hosted receipt covers the installed package in Xvfb/X11 with Mesa
Softpipe. Native Wayland and X11, default-driver shutdown, GTK picker,
snapshot replacement, PIN, native scaling and accessibility are unverified.
The [ledger](TEST_RUN_LEDGER.md#linux-native-acceptance-checkpoint-2026-12-02)
records the hosted LLVMpipe shutdown crash and the Softpipe resize warnings.
PIN help mentions Windows and its widget. Linux App Lock protects access
through the interface and leaves file protection to the operating system.
The [compatibility table](#compatibility) lists unavailable features and
untested platforms, including Drive, widgets, tray and scheduled reminders.

### Future Drive-enabled acceptance

Use an owner-approved OAuth desktop configuration and a fresh nonproduction
Google account and workspace for any enabled Drive candidate. Confirm browser
handoff and loopback callback, missing/locked Secret Service failure, persisted
credentials after restart, Standard exchange with another platform and Private
recovery with a recovery code. Use the existing protocol and account scopes.
Pair enabled artifacts with this evidence before considering cloud availability.

## Release notes draft

### Linux Experimental Preview notes

This Ubuntu 24.04 x86-64 test build includes the offline planner, Calendar,
task editing, local SQLite backups and PIN App Lock. Hosted package
verification passed. Native Linux testers are invited to try the
[checklist](#native-desktop-acceptance) using sample data and report results.
Google Drive, widgets, tray integration, scheduled reminders and in-app Linux
updates are unavailable. See the [full compatibility list](#compatibility).

### Coordinated Linux Experimental release notes

Use once the release gates, shared version and publication are approved.

Todorbit's Linux Experimental desktop build targets Ubuntu 24.04 x86-64.
It includes the offline task workspace, Calendar, projects, saved views,
hotkeys, themes, local SQLite backup and PIN App Lock. The Debian package
installs a desktop launcher and keeps data in your user profile. Linux
downloads include a SHA-256 manifest. Google Drive, desktop widgets, tray
integration, scheduled reminders, launch on login and in-app Linux updates
are deferred. See [Linux compatibility](#compatibility).

## Reddit drafts

Use after the maintainer approves sharing the verified candidate and the
tester guide is reachable. Use the [official Todorbit subreddit](https://www.reddit.com/r/Todorbit/)
for the announcement. Reply in the original thread after its permalink is
confirmed.

### Announcement

**Todorbit Linux Experimental Preview — looking for Ubuntu desktop testers**

> I'm looking for people to try the Todorbit Linux Experimental Preview on
> Ubuntu 24.04 x86-64. Todorbit is a local-first task and calendar planner.
> The hosted install and smoke tests passed. I'd like to see how it runs on
> real Wayland and X11 desktops.
>
> If you can spare a few minutes, try it with sample data. The guide has the
> verified .deb, install steps and a short checklist. It covers saving a task
> across restarts, the file picker, backup and restore, PIN and shutdown.
> Please share the distro, desktop environment and whether you used Wayland
> or X11, even if everything worked.
>
> Google Drive, desktop widgets, tray integration and scheduled reminders
> are outside this preview.
> [Get the Experimental Preview and send feedback](https://github.com/2HIK4/Todorbit/blob/codex/linux-support/docs/LINUX.md#get-the-experimental-preview)

### Reply to the original Linux requester

> Thanks for asking about Linux support. I have a Todorbit Experimental
> Preview for Ubuntu 24.04 x86-64 and I'm looking for people to try it on
> their desktops. If you're up for it, I'd like to hear whether it launches,
> saves a task across restarts and closes cleanly on your setup. Please
> mention your distro, desktop environment and whether you use Wayland or
> X11. The build runs offline with local backups and Google Drive disabled.
> [Verified .deb and quick test steps](https://github.com/2HIK4/Todorbit/blob/codex/linux-support/docs/LINUX.md#get-the-experimental-preview)
