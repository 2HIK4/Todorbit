# Todorbit privacy disclosure

This disclosure describes the experimental Windows and Android builds. The
[website privacy policy](https://2hik4.github.io/Todorbit/privacy.html) is
deployed separately. Google Drive Sync and encrypted snapshot backup require
a compatible account. Branding verification, OAuth domain eligibility and
broad public OAuth compliance remain unresolved.

## Local information

Todorbit keeps planner records in a local SQLite database. Local backups are
not encrypted by Todorbit. Its optional PIN hides the interface; it does not
encrypt local files. Todorbit does not add telemetry or a Todorbit account.
The optional software updater contacts GitHub for release information and
downloads; this is separate from Google backup.

## Smart Import development checkpoint

In an enabled build, Todorbit reads selected .todorbit files locally. The
adapter makes no network requests and executes no imported content. An
Android file provider can retrieve its own file. Drafts are local until
Apply. Created records then follow the profile's existing backup and
Sync settings. Todorbit bundles AI instructions you can copy. Any data
you send to an external service is subject to that service's policy.
[Protocol and AI guide](import-protocol/README.md).

## Optional Google Drive backup

Only after you connect your Google account and request a backup does Todorbit
upload a snapshot to that account's hidden Google Drive application-data
folder. It requests only `drive.appdata`, rather than access to your general
Drive files. Google receives encrypted backup bytes and metadata: backup ID,
kind, app/schema/format versions, encryption status, creation time and size.
Google processes these requests under its own policies.

Todorbit reads the connected account's permission identifier and, when
available, email address or display name to show the account and prevent
accidental account changes. Google handles sign-in through the browser on
Windows and the system sign-in flow on Android. Todorbit does not receive your
Google password. Saved credentials use platform-protected storage for the
selected local profile. Settings exports and backups exclude credentials.

A full backup contains all SQLite records, including managed attachment
bytes, and shareable personalization. That can include private tasks,
notes, event details, history, archived/deleted
records, and paths referencing external files. **External file contents are
not included.** Settings-only backup contains the selected supported settings
categories, without planner database records. Device-only privacy/PIN policy,
OAuth tokens and widget startup/position controls are excluded from the
additional settings payload. See [backup contents](GOOGLE_DRIVE_BACKUP.md).

Backups are encrypted on your device using AES-256-GCM and a key derived from
your recovery passphrase. Todorbit does not save or upload that passphrase
or derived key. Keep it separately: losing it makes the backup unrecoverable.
Downloaded backups are decrypted locally. Opening a full backup for review
creates an unencrypted local SQLite snapshot even if you cancel replacement.
That staged snapshot, approved database restores and local recovery copies
remain on the device separately from the encrypted cloud object.

The app transfers Google user data directly between your device and Google's
API. It does not send backup content or Google account data to a Todorbit
server, advertisers, or AI training services. The implementation uses Google
user data only to provide and protect backup/restore and explicitly enabled sync. There is
no human access to cloud content through a Todorbit service.

## Optional Google Drive synchronization

Settings > Sync enables incremental synchronization with the same Google account
and `drive.appdata` scope. New workspaces default to
**Standard Sync**, which uploads readable planner JSON without Todorbit client-side
encryption or an additional password. Google Drive's transport and storage
protections apply; this mode is not end-to-end encrypted. The payload includes
portable planner records/history, managed attachment bytes and compatible
preferences. External paths, device permissions, widget placement/IDs, privacy
credentials, workspace secrets and OAuth tokens do not sync.

For a new workspace, **Private Encrypted Sync** encrypts operations on the device
with a random AES-256-GCM key. An Argon2id-derived passphrase key encrypts that
workspace key for cloud recovery; only the authenticated encrypted wrapper is
uploaded. Plaintext passphrases, workspace keys and recovery codes are not uploaded.
Google receives ciphertext and non-content operational metadata such as
workspace/device/batch IDs, protocol/schema/mode, object time and size. Protected
profile storage retains the unlocked key. Either the passphrase or separately
saved random recovery code unlocks new private data on another device. Losing all
decryption credentials can make encrypted history unrecoverable.

Legacy encrypted workspaces retain their original code-based recovery and format.
Existing workspace mode conversion and passphrase changes remain unavailable.

Disabling Automatic Sync stops scheduled exchange; explicit Sync Now remains
available. OS scheduling, network access, app lock and authorization constrain
background exchange. See the [sync guide](GOOGLE_DRIVE_SYNC.md) and
[implementation limits](SYNC_OPTIONAL_ENCRYPTION.md).

Sync history is retained without automatic cloud pruning, including competing
and deleted-record revisions needed for recovery. Disconnecting or disabling
sync does not delete that history or its local key. App-data deletion through
Google's controls can affect both sync and independent cloud snapshots. Keep a
verified recoverable copy before deleting cloud application data.

## Retention, deletion and revocation

Cloud snapshots remain until you delete them; Todorbit does not automatically
prune them. In the backup settings, connect the intended account, inspect
the backup history, and choose Delete for each unwanted snapshot. Confirming
deletion permanently removes that snapshot. Keep another recoverable copy.

Disconnect removes this profile's saved Google session from the device; it
keeps cloud snapshots and Google's authorization grant. Reconnect to manage
retained snapshots. You can separately revoke access through
[Google Account connections](https://myaccount.google.com/connections).
Drive's Settings > Manage apps can also manage hidden application data where
Google offers that control. Revoking access is not a verified substitute for
deleting snapshots. Local files and local recovery backups are separate and
remain on your device.

## Contact and publication

Product questions can be filed at
[Todorbit issues](https://github.com/2HIK4/Todorbit/issues); do not post private
records, tokens, passphrases or backup files. Security reporting follows
[SECURITY.md](../SECURITY.md). Before public OAuth deployment, the publisher
must select a monitored support/developer contact in Google Auth Platform,
host this reviewed disclosure and an accurate homepage on their verified
domain, and keep those URLs and the application's disclosures current.
