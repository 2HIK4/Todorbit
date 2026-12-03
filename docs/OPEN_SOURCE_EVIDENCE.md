# Todorbit open-source evidence

Release evidence updated **December 3, 2026**. Todorbit is an independently maintained, MIT-licensed local-first planner for Windows x64 and Android. The [feature catalogue](FEATURES.md), [platform support](PLATFORM_SUPPORT.md), and [contributor guide](../CONTRIBUTING.md) describe the product and where to work on it.

## Source and releases

- [Beta 31](https://github.com/2HIK4/Todorbit/releases/tag/v1.0.19-beta.31) is a public Experimental prerelease from
  [commit `35e90e4`](https://github.com/2HIK4/Todorbit/commit/35e90e48076bd0f251970ada7e97b3d20749e960), build 54, SQLite schema 30, and Sync wire schema 29.
- The [Android signing run](https://github.com/2HIK4/Todorbit/actions/runs/46955728584) produced the production-signed APKs at
  the tag commit. The Windows binaries were built from compiled-input-equivalent
  `f1ab0aa` and are unsigned. The [publication record](https://github.com/2HIK4/Todorbit/blob/feature/todorbit-beta27-refinement/docs/TODORBIT_BETA_31_CANDIDATE.md)
  identifies all 11 assets, their checksums, and Windows Sandbox evidence.
- The [signed 16 KiB run](https://github.com/2HIK4/Todorbit/actions/runs/46972402613) used the published Beta 31 APK to upgrade
  Beta 30 and retain synthetic task data and the selected Calendar mode across
  restart. The runtime harness commit adds migration consent to the test only.
  Physical Android smoke and profiling and elevated Windows GPU/composition
  capture remain [deferred](https://github.com/2HIK4/Todorbit/blob/feature/todorbit-beta27-refinement/docs/DEFERRED_VERIFICATION.md).

## Public activity (November 28 snapshot)

| Measure | Observed |
| --- | --- |
| Public repository creation | October 20, 2026 |
| Published GitHub releases | 42 Experimental prereleases. The Stable latest-release API returned 404. |
| Uploaded Windows and Android binaries across releases | 129 executable, APK, or ZIP assets |
| Cumulative downloads across those binary assets | 501 at observation, including possible repeat downloads and maintainer verification |
| Beta 30 binary downloads | Windows installer 3, portable ZIP 3, Android ARM64 2, universal 3, x86-64 3 |
| Public contribution history | One GitHub-attributed contributor. Four merged PRs authored by the maintainer and zero external merged PR authors at observation. |
| Community Standards | GitHub API reported 100%. Three issue templates are present on the default branch. The API did not return an issue-template link. |
| Automated security & maintenance | GitHub Dependency graph, Dependabot alerts, Dependabot security updates, secret scanning, push protection, and private vulnerability reporting enabled; `.github/dependabot.yml`, CodeQL (`actions`, `python`, `csharp`, and conditional Experimental Android `java-kotlin`), SHA-pinned workflows, aggregate `CI Gate`, and SPDX 2.3 SBOM + non-PR build provenance attestations configured (`actions/attest-build-provenance` verifies CI origin, not Windows Authenticode signing). |

Counts come from [public release metadata](https://api.github.com/repos/2HIK4/Todorbit/releases?per_page=100), [repository metadata](https://api.github.com/repos/2HIK4/Todorbit), [contributors](https://github.com/2HIK4/Todorbit/graphs/contributors), [pull requests](https://github.com/2HIK4/Todorbit/pulls?q=is%3Apr), and [Community Standards](https://github.com/2HIK4/Todorbit/community). Downloads are file requests. Distinct users and active usage are unknown.

## Engineering and contribution

The tagged [architecture map](https://github.com/2HIK4/Todorbit/blob/v1.0.19-beta.31/docs/ARCHITECTURE_MAP.md) and [TDAT guide](https://github.com/2HIK4/Todorbit/blob/v1.0.19-beta.31/docs/DEVELOPER_AUTOMATION_TOOLKIT.md) describe source boundaries, test selection, and disposable fixtures. See the [test ledger](https://github.com/2HIK4/Todorbit/blob/60a6fd6efa724d6541f3e847d1525ecfa78adaf7/docs/TEST_RUN_LEDGER.md) for published receipts. The [contributor tasks](CONTRIBUTOR_TASKS.md) and [roadmap](ROADMAP.md) identify where outside testing and engineering work can help.
