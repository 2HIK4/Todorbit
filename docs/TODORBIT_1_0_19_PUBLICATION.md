# Todorbit 1.0.19 Stable release record

The [normal GitHub release](https://github.com/2HIK4/Todorbit/releases/tag/v1.0.19)
contains build 56 at source 051b49058a3c12d57ec7cd84616c06c484d2bfc5.
It carries Smart Import, Calendar Preview and the unified update system.

| Public package | SHA-256 |
| --- | --- |
| Windows Setup | 0ee5a36aaff8c7ca42115ee75edf06e6e4f2c8fe9c3aaf33db16fa02f22a6c94 |
| Windows Portable | f3b5bba8a796d15ed1db52064a308264c78f0aa82864408b6deb2a13746eea33 |
| Android universal | 320c56bd26e32377bf4b21494a3781b701c159e3ffa12cce1852bafb318e0d7f |
| Android ARM64 | a1626346818d62e39251f4f4ffce09e316fceee9bd1130a3acc67ce39e1c5576 |
| Android x64 | 644cdcb81a86b296f5b41455272dd6c8fb870fe1a573c7fc974cafa2e3c43c60 |

- The [Windows build](https://github.com/2HIK4/Todorbit/actions/runs/47523076552)
  passed. Both exact packages upgraded Beta 31 in Windows Sandbox with
  SQLite integrity, task and unapplied Smart Import draft retention,
  widget settings, and Smart Import shell registration verified.
- The [protected Android build](https://github.com/2HIK4/Todorbit/actions/runs/47523076407)
  passed. The three APKs match the previous production signer. The
  [exact x64 upgrade](https://github.com/2HIK4/Todorbit/actions/runs/47531877451)
  passed on 16 KiB pages and retained the task and Calendar setting.
- The [hosted Smart Import verification](https://github.com/2HIK4/Todorbit/actions/runs/47518350841)
  passed 13 native cases on its verification APK pair. Local TDAT
  passed import safety, Sync journal and incoming Apply checks.
- The five public downloads matched their approved SHA-256 values.
  The Beta 31 selector logic accepted live release metadata from both
  Stable and Pre-release for Windows Setup, Windows Portable, and
  Android ARM64 and x64. This exercised discovery logic and metadata.
- The owner reported passing four manual promotion checks. The cumulative
  ledger keeps them separate from automated evidence. OEM-only cases,
  physical performance measurements and repeat live Google Drive paired
  testing were deferred. Todorbit Dev continues to use its independent feed.

The [Pages deployment](https://github.com/2HIK4/Todorbit/actions/runs/47533929485)
uses the reviewed signed envelope at the
[public update feed](https://2hik4.github.io/Todorbit/updates/feed.json).
