# Install Todorbit

Open [GitHub Releases](https://github.com/2HIK4/Todorbit/releases) and choose
the experimental pre-release you want to install (currently
[Beta 31 (`v1.0.19-beta.31`)](https://github.com/2HIK4/Todorbit/releases/tag/v1.0.19-beta.31)).
Its **Assets** list includes the available packages and SHA-256 checksums. Back
up your current profile before upgrading and keep any passphrase you need for
recovery. Beta 31 prompts before upgrading a schema-29 database to schema 30 and
saves a *Before upgrade* backup. Restore it in a compatible Beta 30 installation
if you need to roll back.

| Platform | Choose this download |
| --- | --- |
| Windows x64 | `Todorbit-<version>-win-x64-setup.exe` or `Todorbit-<version>-win-x64-portable.zip` |
| Android 8.0+ on ARM64 or x86-64 | `Todorbit-<version>-android-universal.apk` (or ABI-specific `android-arm64.apk` / `android-x64.apk`) |

## Verify the download

Use the checksum for the exact filename you downloaded (`SHA256SUMS.txt` for
Windows and `ANDROID-SHA256SUMS.txt` for Android).

```powershell
Get-FileHash -Algorithm SHA256 -LiteralPath '<path-to-downloaded-file>'
```

On a system with `sha256sum`, use `sha256sum "<path-to-downloaded-file>"`.
Open the package only if its SHA-256 matches the release entry.

## Windows

Windows 11 is the primary test platform. Windows 10 acceptance is limited.
The Windows installer and portable ZIP are unsigned, so Windows SmartScreen may
show an unknown-publisher prompt. Both packages bundle the Flutter runtime and
the .NET 10 `TodorbitWidget.exe` companion; no SDKs are needed to run them.

### Installer

Run the verified setup file and follow the prompts. It installs for the
current user under `%LOCALAPPDATA%\Programs\Life Manager` by default and
creates a Start menu shortcut. The installed app stores data outside the
program directory in `%APPDATA%\TodoPilot`.

If Todorbit offers to import an older `%APPDATA%\Life Manager` profile, review
the source and destination first; canceling leaves old files in place. Keep
old profiles and backups until you verify your records in the upgraded
installation.

### Portable ZIP

Extract the complete ZIP and run `Todorbit.exe` inside the extracted folder.
Keep the folder intact, including `TodorbitWidget.exe`, DLLs, `data`, and
`PORTABLE-MODE`.

Portable data lives in `%APPDATA%\TodoPilot\portable-<location-id>`. Moving or
extracting the portable folder to a different path selects a distinct profile.
To upgrade or move a portable copy safely:

1. In the old copy, open **Settings > Privacy & Data** to inspect the active
   profile path and export a verified SQLite backup outside both folders.
2. Close Todorbit and the native widget. Keep the old folder as a rollback copy.
3. Extract the new ZIP. If extracting to a new path, import the verified
   backup through Todorbit's reviewed SQLite import flow (or replace files in
   the exact same path while preserving `PORTABLE-MODE`).
4. Verify your tasks, settings, and managed attachments before discarding old copies.

Show the native Tasks or Calendar desktop widget from the sidebar or **Settings > Widget**;
it can remain running in the tray after the main window closes. Right-click any
widget for quick view, opacity, layout lock, and theme controls.

### Smart Import in the unreleased Experimental checkpoint

An enabled installed build registers **Open with Todorbit** for .todorbit.
Choose Todorbit in Explorer, or open the file from Library inside the
app. Portable builds support Library, Explorer drag and drop, or
`--import-file` with a quoted drive path. Open a file to review the draft
in List and Calendar before Apply. Packaged file-association acceptance
is tracked in the [verification backlog](DEFERRED_VERIFICATION.md).

## Android

1. Download and verify the production-signed APK from the release.
2. Open the APK. Grant your browser/file manager install permission if prompted
   (you can disable that permission afterward).
3. You can use Todorbit completely offline without signing in. Tasks and
   Calendar launcher widgets are available through your Android launcher, and
   other apps can share files directly into Todorbit's **Shared Inbox**.

Upgrades require an APK signed with the same publisher key. GitHub builds also
support in-app update checking/downloading with native `ApkVerifier` checks.
Always export a backup before uninstalling on Android, because uninstalling
removes app-private storage.

See [Platform support](PLATFORM_SUPPORT.md), [Privacy disclosure](PRIVACY.md),
and [Deferred verification](DEFERRED_VERIFICATION.md) for current platform limits.

## Moving from the old updater

The Beta 32 bridge requires no uninstall. It will become available after
the candidate is verified and published. Beta 31's **Pre-release** setting
can discover the Experimental bridge. If you use the old **Stable** setting,
download the verified package for your installation from the published
release and apply it in place.

- **Windows installed.** Close Todorbit and its widget, then run the
  verified per-user installer from the same account and install path.
- **Windows portable.** Export a verified backup, close the app and
  companion, and keep a copy of the old bundle. Replace it with the entire
  extracted bundle at the exact original path. The path determines the
  profile. Open it and check your tasks and settings before removing
  recovery files.
- **Android GitHub.** Install the matching architecture or universal
  production-signed APK over the existing app and approve Android's
  installer. Keep the installed app if Android reports a certificate or
  package mismatch. The Play distribution follows Google Play.

After the bridge, Settings uses the signed public approval feed. Both old
channel preferences converge to the same update source. The prior automatic
check preference carries over, and existing profiles can opt in to
unattended downloads.
