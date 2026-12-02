# Digest: Dimension 1 — Local-First Storage Bake-Off (Options A, B, C)

**Accessed:** 2026-12-01  
**Scope:** Requirements & weights, candidate screening (Options A/B/C + ecosystem wildcards Dolt, Litestream, cr-sqlite, DuckDB, Datasette), Git diff/merge ergonomics, crash/corrupt-write durability, schema evolution, 50k-row performance, concurrency, and red-team counter-evidence.

## Claims Extracted

1. **SQLite WAL multi-file & network-sync constraint**
   - Claim: SQLite WAL mode creates quasi-persistent `-wal` and `-shm` files alongside the main `.db` file, requires all processes to be on the same host computer, and does not work over network filesystems because processes must share memory via the `-shm` wal-index.
   - Source: https://www.sqlite.org/wal.html
   - Publisher: SQLite Consortium (sqlite.org)
   - Pub date: Ongoing official docs (WAL introduced 3.7.0 / 2010-07-21; updated through 2026)
   - Accessed: 2026-12-01
   - Confidence: high
   - Class: architecture/compatibility

2. **SQLite corruption via mispaired hot journals / live copying**
   - Claim: Copying an SQLite database file while a transaction is active, deleting a hot `-journal`/`-wal` file, or mispairing a database file with a mismatched journal/WAL file leads directly to database corruption; safe live backup requires `VACUUM INTO`, the Online Backup API, or `sqlite3_rsync` (added in SQLite 3.47.0, 2024-10-21).
   - Source: https://www.sqlite.org/howtocorrupt.html
   - Publisher: SQLite Consortium (sqlite.org)
   - Pub date: Updated 2024-10+ (references SQLite 3.47.0)
   - Accessed: 2026-12-01
   - Confidence: high
   - Class: failure-mode/compatibility

3. **SQLite `sqldiff` limitations for Git**
   - Claim: SQLite ships `sqldiff` to emit SQL diffs between two `.sqlite` files (pairing rows by `rowid` or `--primarykey`), and `.dump` can power Git `textconv` read-only diffs, but Git cannot natively 3-way merge binary SQLite files without lossy dump-merge-rebuild scripts.
   - Source: https://www.sqlite.org/sqldiff.html
   - Publisher: SQLite Consortium (sqlite.org)
   - Pub date: Official documentation
   - Accessed: 2026-12-01
   - Confidence: high
   - Class: integration/tooling

4. **SQLite as an archival application file format**
   - Claim: SQLite provides ACID atomic commits (rollback journal or WAL), `STRICT`/constraint enforcement, cross-platform single-file portability, concurrent multi-process reads/writes on a single host, and built-in FTS5 full-text search (including `unicode61` and `trigram` tokenizers).
   - Sources: https://www.sqlite.org/appfileformat.html ; https://www.sqlite.org/atomiccommit.html ; https://www.sqlite.org/fts5.html
   - Publisher: SQLite Consortium (sqlite.org)
   - Pub date: Official documentation
   - Accessed: 2026-12-01
   - Confidence: high
   - Class: architecture/capability

5. **`sqlite-diffable` proves SQLite-to-NDJSON Git-diffable pattern**
   - Claim: Simon Willison's `sqlite-diffable` (142 stars, pushed 2025-05) dumps SQLite tables into deterministic `.ndjson` row files plus `.metadata.json` so Git tracks row-level history cleanly, and reloads them via `sqlite-diffable load --replace`.
   - Source: https://github.com/simonw/sqlite-diffable
   - Publisher: Simon Willison (GitHub)
   - Pub date: 2025-05-05 (last push)
   - Accessed: 2026-12-01
   - Confidence: high
   - Class: pattern/ecosystem

6. **Git `merge=union` ergonomics and ordering caveat**
   - Claim: Git's built-in `.gitattributes` `merge=union` driver runs a 3-way text merge taking lines from both versions without conflict markers, making it suitable for append-only JSONL logs, but Git's official manual warns it "tends to leave the added lines in the resulting file in random order" and requires readers not to depend on physical line order.
   - Source: https://git-scm.com/docs/gitattributes
   - Publisher: Git Project (git-scm.com)
   - Pub date: Official documentation
   - Accessed: 2026-12-01
   - Confidence: high
   - Class: architecture/compatibility

7. **Taskwarrior 3.0 abandoned plain-text `.data` files for SQLite/TaskChampion**
   - Claim: Taskwarrior 3.x (6,194 stars, active 2026-11) replaced v2.x's plain-text `.data` files with `taskchampion.sqlite3` backed by an operation-log replica sync engine (cloud object storage, local file, or Git replica), eliminating plain-text sync corruption and adding ACID guarantees, while preserving plain-text portability via `task export` JSON.
   - Sources: https://taskwarrior.org/docs/upgrade-3/ ; https://github.com/GothenburgBitFactory/taskwarrior/blob/develop/doc/man/task-sync.5.in
   - Publisher: Gothenburg Bit Factory
   - Pub date: 2024–2026 (Copyright 2026)
   - Accessed: 2026-12-01
   - Confidence: high
   - Class: failure-mode/pattern

8. **Beancount plain-text canonical + lazy cache threshold (`1.0s`) and BQL**
   - Claim: Beancount (6,225 stars, pushed 2026-08) keeps plain-text files as canonical source of truth, only writes a derived `.picklecache` when parse runtime exceeds `PICKLE_CACHE_THRESHOLD = 1.0` second (`beancount/loader.py`), and rejected SQLite as primary query layer (`bean-sql`) because flat SQL maps poorly onto domain-specific accounting invariants, building `bean-query` instead.
   - Sources: https://github.com/beancount/beancount/blob/master/beancount/loader.py ; https://beancount.github.io/docs/beancount_query_language/
   - Publisher: Martin Blais / Beancount Project
   - Pub date: 2026-08-23 (repo push)
   - Accessed: 2026-12-01
   - Confidence: high
   - Class: architecture/performance

9. **hledger plain-text throughput benchmarks (September 2026)**
   - Claim: On an M5 Pro running hledger 1.99.5 (Sep 2026), hledger parses ~40,000 messy real-world transactions/sec (~80,000 simple TPS) directly from plain text, reporting on a 20-year personal journal (21k transactions across 87 files) in 0.53s (`stats`) and 0.61s (`balance`) using ~170 MB RAM.
   - Source: https://github.com/hledgerorg/hledger/blob/main/doc/PERFORMANCE.md
   - Publisher: Simon Michael / hledger Project
   - Pub date: 2026-09
   - Accessed: 2026-12-01
   - Confidence: high
   - Class: performance/scale

10. **Empirical 50,000-row food-log microbenchmark (local verification)**
    - Claim: On local macOS SSD with Python 3.14, 50,000 realistic Platelog item rows (~10+ years at 13.7 items/day) occupy 11.06 MB as JSONL (4.86 MB CSV, 7.55 MB SQLite); full cold JSONL scan+daily aggregation takes 101.2 ms (92.0 ms CSV; 0.68 ms for a 300-row monthly JSONL partition); full cold SQLite rebuild+date index from 50k JSONL rows takes 172.6 ms; warm SQLite all-days aggregation takes 7.2 ms and single-day lookup 0.04 ms.
    - Source: Local reproducible benchmark run in this session (corroborating hledger's sub-second scale for 20k–50k plain-text records).
    - Publisher: Direct empirical measurement (local run)
    - Pub date: 2026-12-01
    - Accessed: 2026-12-01
    - Confidence: high (order-of-magnitude corroborated by hledger Sep 2026 benchmark)
    - Class: performance/scale

11. **Beads (`gastownhall/beads`) postmortem of bidirectional SQLite + JSONL in Git**
    - Claim: Beads (29,300 stars, created Oct 2025 by Steve Yegge) originally used a local SQLite database synced bidirectionally with a Git-tracked JSONL file, but migrated to Dolt (pinned v2.6.0) in early 2026 because synchronizing two distinct systems of record ("a fragile SQLite + JSONL export system") broke under concurrent multi-agent write storms and line-based JSONL merges.
    - Sources: https://www.dolthub.com/blog/2026-10-23-beads-birthday/ ; https://github.com/gastownhall/beads/blob/main/docs/architecture/index.md ; https://github.com/gastownhall/beads/blob/main/docs/architecture/dolt.md
    - Publisher: DoltHub (Tim Sehn) & Gastownhall/Beads Project
    - Pub date: 2026-10-23 (blog) / 2026-12-01 (repo)
    - Accessed: 2026-12-01
    - Confidence: high
    - Class: failure-mode/pattern

12. **"File over app" durability philosophy (Obsidian ecosystem)**
    - Claim: Steph Ango's "File over app" principle (2023) articulates why personal long-term records (5–10+ years) belong in human-readable, tool-independent files rather than app-locked binary stores: software is ephemeral while open plain-text formats remain inspectable and recoverable indefinitely.
    - Source: https://stephango.com/file-over-app
    - Publisher: Steph Ango (Obsidian CEO)
    - Pub date: 2023-07-01
    - Accessed: 2026-12-01
    - Confidence: high
    - Class: pattern/philosophy

13. **Ecosystem screen of wildcards: DuckDB 2.0, Litestream 0.5, Datasette, Dolt 2.6, cr-sqlite**
    - Claim: Ecosystem vitality as of Dec 2026: DuckDB 2.0 LTS (43.6k stars, pushed 2026-12-01) natively queries raw JSONL/CSV without import; Litestream v0.5.x (14.7k stars, pushed 2026-12-02) streams SQLite WAL to object storage (requires daemon/remote bucket, failing "just a folder"); Datasette (11.7k stars, pushed 2026-12-01) provides rich read-only web exploration over any SQLite file (including a derived cache!); Dolt (25.0k stars, pushed 2026-12-02) offers Git-like cell-level SQL merges but replaces plain files with a custom binary DB engine (failing zero-dependency inspectability); `vlcn-io/cr-sqlite` (3.8k stars, pushed 2026-08-10) has slowed velocity and adds CRDT debugging complexity.
    - Sources: https://duckdb.org/docs/2.0/data/json/overview.html ; https://litestream.io/how-it-works/ ; https://github.com/simonw/datasette ; https://github.com/dolthub/dolt ; https://github.com/vlcn-io/cr-sqlite
    - Publisher: Respective project repositories / official docs
    - Pub date: 2026-08 to 2026-12
    - Accessed: 2026-12-01
    - Confidence: high
    - Class: ecosystem/version

## Red-Team Counter-Evidence Against Option C (Hybrid)
- **Counter-argument 1 (Dual-store desync):** Beads' real-world abandonment of SQLite+JSONL shows that *bidirectional* sync between SQLite and JSONL creates fragile split-brain bugs; mitigating this requires strict unidirectionality (writes append to canonical JSONL first; SQLite is strictly ephemeral, `.gitignore`d, content-hashed, and disposable).
- **Counter-argument 2 (YAGNI at 50k rows):** Because 50k JSONL rows scan in ~101 ms in Python and a single month scans in 0.68 ms, shipping a persistent SQLite cache on day 1 may be premature; Platelog can use Option A's canonical plain-text layout immediately and build the ephemeral SQLite cache (or query via in-memory SQLite/DuckDB) lazily only when multi-year SQL or FTS5 alias search is needed.
- **Counter-argument 3 (Crash durability on plain text):** Unlike SQLite's battle-tested atomic commit, plain-text mutations require explicit `flock` + POSIX `temp + fsync + rename + dir_fsync` (for catalog/recipe YAML/JSON edits) or `O_APPEND` + line-level validation (for JSONL logs).
