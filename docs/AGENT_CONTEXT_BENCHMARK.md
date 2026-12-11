# Agent context retrieval benchmark (2026-12-11)

**Decision: DISCARD the excerpt prototype.** It returned identical scoped matches and detected a changed checkpoint, but it read the same files, emitted roughly twice as much text in aggregate (2,348 versus 1,173 bytes), and took 1.9–2.7× as long as targeted search. Keep using the existing [TDAT discovery workflow](DEVELOPER_AUTOMATION_TOOLKIT.md#repository-context).

## Current capabilities and gaps

Git-tracked [Decisions](DECISIONS.md), [Progress](PROGRESS.md), the [architecture map](ARCHITECTURE_MAP.md), and the [verification ledger](TEST_RUN_LEDGER.md) already provide shared knowledge across agent clients. TDAT resolves known features to owners, tests, and constraints. Repository context search ranks paths, headings, test titles, and definitions, using Python AST and heuristics for languages such as Dart. Its worktree-local index checks file hashes and binds cache identity to the worktree, branch, and commit. TDAT engineering memory stores commit-tagged, supersedable hypotheses in the Git common directory, where linked worktrees share them. Verification receipts have separate evidence requirements.

Search references do not expose source hashes or retrieve prose within Markdown sections. An old handoff can rank well even after its implementation lands. For example, Progress still describes the repository-intelligence checkout as awaiting review, while its implementation commit is already an ancestor of the Experimental baseline and the source contains follow-up corrections. Git ancestry establishes integration. Current review status requires its own evidence. Dart compiler-resolved references also remain outside TDAT's lexical search.

## Three approaches

| Approach | Assessment |
| --- | --- |
| Existing Markdown and TDAT, with scoped excerpts | Prototyped a dependency-free Python reader for explicit tracked paths. It returned bounded excerpts with path, line, HEAD, Git status, and SHA-256 from the bytes read. It created no index, used no network, and labeled excerpts as untrusted. The repository and its rules retain authority. Obsidian can read these local Markdown files, so a second vault adds maintenance with no demonstrated retrieval benefit. [Obsidian storage](https://obsidian.md/help/Files%2Band%2Bfolders/How%2BObsidian%2Bstores%2Bdata) · [Obsidian license terms](https://obsidian.md/license) |
| Serena with language servers | Offers resolved symbol navigation through MCP, including Dart through the Dart SDK's language server. The application is GPL-3.0-or-later and SolidLSP is MIT. Windows configuration is documented. The install, server configuration, and language server lifecycle are extra work for a capability gap these scenarios did not require. [Serena and licenses](https://github.com/oraios/serena#license) · [Windows and Dart configuration](https://github.com/oraios/serena/blob/main/docs/02-usage/050_configuration.md) |
| SQLite FTS5 | Public-domain SQLite offers ranked text retrieval through FTS5 on builds with the extension enabled. It would add index maintenance and invalidation for a corpus already covered by feature routes, lexical ranking, and targeted search. It would leave compiler-resolved navigation to language tooling. [FTS5](https://www.sqlite.org/fts5.html) · [SQLite copyright](https://sqlite.org/copyright-release.pdf) |

## Controlled measurements

Windows, Python 3.14.5 and ripgrep 15.2.0 on Experimental `9c428c51a0c3d8fd1640a25511940bff566bf8d4`. The targeted baseline used scoped `rg -n -i`, `git rev-parse HEAD` and path-scoped `git status --porcelain=v1`. Both received the same paths and regexes. The prototype replaced ripgrep with an explicit file read and added a tracked-path check and content fingerprints. It was run as a separate Python process. The two execution orders were alternated over three timed pairs per scenario. Times are median local process elapsed times. Output is UTF-8 bytes with normalized newlines. The TDAT discovery column is a separate, single descriptive-query run per scenario with `-Limit 2 -MaxChars 4000 -Json`. It measures ranked references, so its bytes and times are not a like-for-like comparison with scoped excerpts.

| Scenario | Scoped files read, both | Matching lines, both | Bytes, baseline → prototype | Median ms, baseline → prototype | TDAT discovery, bytes / ms / scoped paths surfaced |
| --- | ---: | ---: | ---: | ---: | --- |
| Locate context implementation, invalidation test, and Quick verification command | 3 | 3 | 365 → 831 | 197.9 → 436.7 | 1,670 / 4,070.7 / 2 of 3 |
| Trace fractional timer timestamps from architecture map to repository and prior decision | 3 | 3 | 512 → 965 | 220.4 → 427.9 | 1,789 / 4,445.1 / 1 of 3 |
| Resume a context-search review and identify a changed Progress note | 2 | 3 | 296 → 552 | 187.7 → 511.8 | 1,716 / 4,474.9 / 2 of 2 |

The first scenario searched the implementation, test and Testing guide for `def search(`, `test_incremental_refresh_and_invalidation` and the targeted Quick invocation. The second used `Equal-width fractional|store equal-width fractions|lib/data/time_repository\.dart` against the timer repository, Decisions and architecture map. The third used `reviewed commit .f19f41f|Corrections cover resume evidence|BENCHMARK STALE CLAIM` against Progress and the test ledger. The synthetic line was appended only after the TDAT discovery run. Scoped Git status identified the local edit in both workflows, while the prototype also detected a mismatch against the prior content fingerprint. The original bytes were restored. The fingerprint only establishes text identity.

Scoped retrieval matched all expected paths in both workflows. Both can fit in one shell tool call. The baseline used three underlying commands and the prototype used a Python launcher plus three Git subprocesses. Redundant file exploration fell by zero. TDAT reported 967 indexed entries in each discovery sample, with one query-cache hit and two misses. These fixtures supply exact paths and terms to the scoped methods. Agent token counts, task-completion time, unknown-path semantic recall, and cross-client behavior were unmeasured. The benchmark supports discarding this implementation. It does not establish the performance of other retrieval techniques.

The standalone prototype was discarded. No new dependency, persistent memory, index, agent instruction, product code, or runtime verification was needed. The research and results are recorded here.
