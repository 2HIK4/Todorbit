# Todorbit open-source evidence

Release evidence updated **2026-12-03 (UTC+03:00)**. This document summarizes
publicly verifiable evidence of Todorbit's engineering maturity and distribution
without inventing user counts, telemetry, or adoption metrics.

## Product and distribution

Todorbit is an independently maintained, MIT-licensed cross-platform planner
for Windows x64 (`Workspace` + native .NET 10 Explorer-hosted
`TodorbitWidget.exe`) and Android API 26+ (`MobileWorkspace` + `RemoteViews`
home-screen widgets).
[Beta 31 (`v1.0.19-beta.31`)](https://github.com/2HIK4/Todorbit/releases/tag/v1.0.19-beta.31)
ships Windows x64 packages and Android ARM64/x86-64/universal APKs.
The tag resolves to [`35e90e4`](https://github.com/2HIK4/Todorbit/commit/35e90e48076bd0f251970ada7e97b3d20749e960).
The Windows packages were built from compiled-input-equivalent `f1ab0aa`;
the Android signing run built at the tag commit. The [publication record](TODORBIT_BETA_31_CANDIDATE.md)
links the [11-asset inventory](TODORBIT_BETA_31_PUBLICATION_ASSETS.json),
Windows Sandbox acceptance, live Drive Sync evidence, and the
[signed Android 16 KiB upgrade](https://github.com/2HIK4/Todorbit/actions/runs/46972402613).
The release uses SQLite schema 30 with Sync wire schema 29. See
[Platform support](PLATFORM_SUPPORT.md) and the [feature catalogue](FEATURES.md).

## Public activity (verified via GitHub API on 2026-11-27 / 2026-11-28 UTC+03:00)

| Measure | Observed |
| --- | --- |
| Published GitHub releases | 44 (no Stable release published yet; `/releases/latest` returns 404) |
| Beta 29 Windows setup downloads (`Todorbit-1.0.19-beta.29-win-x64-setup.exe`) | 11 |
| Beta 29 Windows portable ZIP downloads (`Todorbit-1.0.19-beta.29-win-x64-portable.zip`) | 28 |
| Beta 29 Android APK downloads (`universal` + `arm64` + `x64`) | 7+ (prior Beta 29 line prior to Beta 30 publication) |
| Public pull requests | 6 from the repository owner (4 merged: #1, #4, #5, #6; 2 open: #2, #3) |

Sources: [Beta 30 release API](https://api.github.com/repos/2HIK4/Todorbit/releases/tags/v1.0.19-beta.30),
[all releases](https://github.com/2HIK4/Todorbit/releases), and
[pull requests](https://github.com/2HIK4/Todorbit/pulls?q=is%3Apr). GitHub asset
download counters include maintainer verification checks and repeat fetches;
Todorbit collects zero analytics or user telemetry, so distinct active users
are unknown.

## Next public milestones

- Prioritize the reliability, accessibility, and multi-monitor/device manual acceptance gates in [Deferred verification](DEFERRED_VERIFICATION.md) and [Roadmap](ROADMAP.md).
- Onboard community contributors cleanly using [CONTRIBUTING.md](../CONTRIBUTING.md), [Contributor tasks](CONTRIBUTOR_TASKS.md), and the [TDAT engineering toolkit](DEVELOPER_AUTOMATION_TOOLKIT.md).
- Public default branch (`main`, synchronized via [PR #6](https://github.com/2HIK4/Todorbit/pull/6)) and [GitHub Pages site](https://2hik4.github.io/Todorbit/) (deployed via [`46065232969`](https://github.com/2HIK4/Todorbit/actions/runs/46065232969)) are live without modifying Stable application binaries until owner release approval.
