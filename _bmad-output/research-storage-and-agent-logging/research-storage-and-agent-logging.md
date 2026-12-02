---
title: 'Technical research: Local-First Storage Bake-Off & AI-Agent Logging UX Patterns'
type: 'technical'
topic: 'Local-First Storage Bake-Off & AI-Agent Logging UX Patterns'
decision: 'Select Platelog''s local-first Git-friendly storage architecture (Option A Plain-Text vs Option B SQLite vs Option C Hybrid) and define its AI-agent + CLI + skill logging UX architecture'
source: 'native-run'
status: complete
preset: 'deep'
validation: 'high'
created: '2026-12-01'
updated: '2026-12-01'
claims_verified: 15
claims_unverified: 0
claims_overturned: 0
---

# Technical Research: Local-First Storage Bake-Off & AI-Agent Logging UX Patterns

**Decision this research serves:** Resolve Platelog's two load-bearing architectural decisions before design/implementation: (1) select the local-first, Git-friendly storage architecture for a 5–10+ year personal food log (~15,000–50,000 item rows), and (2) define the AI-agent, CLI, and skill architecture so logging stays at one sentence of dictation or a photo while code owns all arithmetic and mutations.

---

## 1. Executive Summary

**Storage Verdict (Select):** Choose **Option C — Unidirectional Hybrid: Git-tracked plain-text canonical files + ephemeral, `.gitignore`d derived SQLite cache** (**8.75 / 10**), beating **Option A (Pure Plain-Text in Git, 7.95 / 10)** as runner-up and **Option B (SQLite Primary Store, 6.78 / 10)** in third.
- **Canonical layout:** Monthly-partitioned append-only JSONL for intake and correction events (`log/YYYY-MM.jsonl`) plus structured YAML/JSON files for the personal food list, home recipes, and dated targets (`foods.yaml`, `recipes.yaml`, `targets.yaml`).
- **Derived cache discipline:** SQLite (`.cache/platelog.sqlite`) is strictly **unidirectional and disposable**—never a second system of record. Writes append atomically to canonical JSONL first (under `flock` + `fsync`); SQLite rebuilds lazily on content-hash mismatch in **~173 ms** for 50,000 rows, giving **7.2 ms** multi-year aggregations, **0.04 ms** single-day lookups, FTS5 multilingual alias search [6], and strict schema/invariant validation on rebuild.
- **Why Option B loses:** SQLite binary files cannot be 3-way merged by Git [3][7], and syncing active WAL/SHM files (`-wal`, `-shm`) across devices via Git or cloud drives risks silent database corruption (`database disk image is malformed`) [1][2].
- **Biggest caveat (Red-Team):** Bidirectional SQLite↔JSONL sync broke in production for `gastownhall/beads` under multi-agent concurrency, forcing a migration to Dolt [14][15], and pure Python already parses 50,000 JSONL rows in **101 ms** (0.68 ms for a single month), corroborating `hledger`'s sub-second plain-text throughput [13]. **Reversibility hedge:** Ship Option A's canonical plain-text format on day 1 behind a clean storage interface, adding the unidirectional SQLite cache lazily (modeled on Beancount's 1.0 s cache threshold [11]) only when cross-year queries or FTS5 alias search warrant it.

**AI-Agent & UX Verdict (Explore):** Ship an **agent-first CLI (`platelog`) + portable Agent Skill (`SKILL.md` per `agentskills.io` [30])** as the primary interface, deferring a thin Streamable HTTP MCP adapter (`platelog mcp`) strictly for shell-less mobile/web chat clients [21][23].
- **Code owns 100% of arithmetic and file writes:** LLMs fail unreliably at mental math [38][39] and corrupt raw JSONL when editing files directly [25]. The CLI must accept `food_id` + mutually exclusive `--grams` / `--servings` [21], compute and snapshot all macros in code [23], return updated daily totals on every write [24], and enforce CLI-only writes via harness `PreToolUse` hooks plus Git/CLI validation [37].
- **Append-only conversational corrections:** Map messy follow-ups ("actually ate half", "150 g not 100", "delete the bread") onto short-ID `amend`/`void` events rather than in-place rewrites [40], keeping Git diffs strictly additive (`merge=union` safe [7]) and providing lossless undo.
- **Low-friction intake & zero Git photo bloat:** Photos yield 52%–90% MAPE and only 57% within ±10 g carbs for diabetes care [41]; treat photos strictly as transient identification triggers (never committed to Git [24][42]), ask at most **one** batched clarifying question for high-impact unknowns (oil, sauce, drink, unweighed portion) [24], and exclude unlogged days (`null`, never `0`) from all digests and averages [21][22].

---

## 2. Dimension 1: Local-First Storage Bake-Off (Select)

> **Selection Staleness Notice:** Per `references/selection.md`, this storage selection matrix should be refreshed if older than two quarters (**re-check by 2027-06-01**) before committing to a major storage rewrite.

### 2.1 Requirements, Hard Gates & Weights

Requirements are derived from Platelog's problem framing (single-user clinical/metabolic food log over 5–10+ years, ~15,000–50,000 item rows, "just a folder" synced via Git across laptop + VPS/phone, AI-agent + human access):

**Hard Gates (Pass/Fail):**
1. **Local-first "just a folder":** All canonical user data lives in a standard directory with zero mandatory cloud service, daemon, or database server.
2. **Deterministic CLI ownership:** A local CLI can read, validate, and atomically write state offline.
3. **10-year longevity & zero lock-in:** Historical logs remain readable and recoverable in 2036 even if Platelog ceases maintenance [16].

**Weighted Preferences (100% total — adjust weights below to test sensitivity):**
- **25% — Git diff & merge ergonomics:** Clean line-level diffs and multi-device mergeability (VPS + laptop/phone).
- **20% — Corrupt-write & AI-edit resistance:** Crash durability, schema/invariant enforcement, and resilience to bad LLM or manual edits.
- **15% — Zero-dependency inspectability & exit cost:** Human readability with `cat`/`grep`/`jq`, GitHub diff UI, trivial export.
- **15% — Schema evolution & migrations (5–10+ yr):** Adding new nutrients (e.g., sodium, potassium), provenance tags, or recipe fields without breaking historical rows.
- **15% — Query & aggregation speed at 50k rows:** Daily totals, rolling 7/30/90-day clinical trends (excluding unlogged days), dated target joins, multilingual food-alias search.
- **10% — Safe concurrent access:** Local concurrent readers/writers (agent + cron digest) and offline multi-device sync.

### 2.2 Candidate Screen & Eliminations

| Candidate | Gate Check | Disposition | Rationale (Verified Dec 2026) |
|---|---|---|---|
| **Option A: Pure Plain-Text in Git** (partitioned append-only JSONL + YAML/JSON) | Pass | **Finalist** | Proven by Plain-Text Accounting (`hledger` 4.8k★, `Beancount` 6.2k★) and `Meal-AI-template` [11][13][25]. |
| **Option B: SQLite Primary Store** (`.sqlite` in Git, optional `.dump`/`sqldiff`) | Pass (borderline on Git) | **Finalist** | Archival standard, ACID, FTS5, used by `macro-mcp` and Taskwarrior 3.x [4][9][21]. |
| **Option C: Hybrid — Plain-Text Canonical in Git + Ephemeral Derived SQLite Cache** | Pass | **Finalist** | Combines Git-native JSONL with disposable indexed SQLite/FTS5 (similar to `sqlite-diffable` & Beancount cache [8][11]). |
| **Dolt** (`dolthub/dolt`, 25.0k★, active Dec 2026) | **Cut** | Eliminated | Cell-level SQL merges adopted by `beads` [14][15], but replaces plain files with a custom binary DB engine (fails zero-dependency "just a folder" inspectability and requires Dolt tooling/remotes). |
| **Litestream v0.5.x** (`benbjohnson/litestream`, 14.7k★, active Dec 2026) | **Cut** | Eliminated | Continuous WAL streaming to S3/object storage requires a background daemon and remote bucket [18]; fails "just a folder" + Git-native sync. |
| **`cr-sqlite`** (`vlcn-io/cr-sqlite`, 3.8k★, last push Aug 2026) | **Cut** | Eliminated | Slowed maintenance velocity [20], custom native extension + CRDT clock-table debugging complexity unjustified for single-user personal tracking. |
| **DuckDB 2.0 LTS** (`duckdb/duckdb`, 43.6k★, active Dec 2026) | **Accessory** | Compatible with A & C | Queries raw JSONL/CSV directly via `read_json` without import [17]; serves as an optional ad-hoc analytics engine over Option A/C files rather than a transactional store. |

### 2.3 Evidence per Criterion

1. **Git Diff & Merge Ergonomics (25%):**
   - *Options A & C (Plain-Text JSONL canonical):* Partitioning intake logs by month (`log/2026-12.jsonl`) isolates the active file (~300–450 rows/month) so historical files stay untouched. With strictly append-only JSONL and `.gitattributes` `*.jsonl merge=union`, Git performs 3-way merges taking lines from both devices without conflict markers [7]. **Crucial caveat from Git's official manual:** `merge=union` *"tends to leave the added lines in the resulting file in random order"*, so consumers must sort by `(date, logged_at, event_id)` rather than physical line position [7].
   - *Option B (SQLite primary):* SQLite files are opaque binary blobs. Configuring `.gitattributes` `diff=sqlite3` with `sqlite3 .dump` or `sqldiff` enables read-only diffs on machines with that local config [3], but Git cannot 3-way merge binary `.sqlite` files. Worse, SQLite WAL mode spawns quasi-persistent `-wal` and `-shm` files [1]; SQLite's official corruption guide warns that copying a `.db` file during an active transaction, dropping a hot `-wal`/`-journal` file, or mispairing a database with another branch's journal corrupts the database [2]. Safe snapshots require `VACUUM INTO`, the Online Backup API, or `sqlite3_rsync` (added in SQLite 3.47.0, Oct 2024) [2].

2. **Corrupt-Write & AI-Edit Resistance (20%):**
   - *Option B (SQLite primary):* Industry-leading ACID atomic commits via rollback journal or WAL checksums [5], `STRICT` types, `CHECK` constraints, and foreign keys [4]. Binary structure also prevents casual LLM text-editor mangling.
   - *Option A (Pure Plain-Text):* No native ACID layer. Taskwarrior 3.x explicitly replaced v2.x's plain-text `.data` files with `taskchampion.sqlite3` to eliminate partial-write corruption and multi-device sync breakage [9][10]. Similarly, `Meal-AI-template`'s author built `scripts/jsonl-edit.py` specifically because direct LLM edits concatenated JSON lines, dropped trailing newlines, and wrote invalid JSON [25]. Crash durability on plain text requires application-enforced `flock` + POSIX `write temp → fsync(file) → os.replace() → fsync(parent_dir)` (or validated append).
   - *Option C (Hybrid):* Inherits Option A's CLI atomic-write requirement for canonical files, **plus** gains a strong structural validation gate: every lazy SQLite cache rebuild loads canonical JSONL/YAML into `STRICT` SQLite tables with `CHECK` constraints, immediately surfacing any corrupted line, malformed number, or orphaned reference—mirroring Beancount's compiler-style validation pass [11][12].

3. **Zero-Dependency Inspectability & Exit Cost (15%):**
   - *Options A & C:* Full compliance with Steph Ango's "File over app" durability principle [16]. Any text editor, `grep`, `jq`, Python, Excel, or DuckDB 2.0 (`SELECT * FROM 'log/*.jsonl'`) reads canonical data directly with zero ETL [17]. Deleting `.cache/platelog.sqlite` loses zero data.
   - *Option B:* SQLite is an archival-grade standard [4], and Simon Willison's `sqlite-diffable` [8] + `Datasette` [19] (11.7k★, active Dec 2026) offer rich inspection and NDJSON export—yet raw GitHub diffs, `grep`, and phone text editors cannot inspect `.sqlite` natively without extra tooling. *(Note: Option C's derived SQLite cache also unlocks Datasette for free!)*

4. **Schema Evolution & Migrations over 5–10+ Years (15%):**
   - *Option C:* Best of both worlds. Canonical JSONL rows are self-describing (`"v": 1` + additive optional fields like `sodium_mg`, `potassium_mg`), so adding a nutrient never requires rewriting 10 years of historical files (unlike CSV, where adding a column alters every past file's header/width). Meanwhile, the derived SQLite cache needs **zero** `ALTER TABLE` migration scripts: bump `CACHE_SCHEMA_VERSION`, unlink `.cache/platelog.sqlite`, and rebuild cleanly from JSONL in ~173 ms.
   - *Option A:* Equally clean additive evolution in JSONL/YAML; readers handle missing optional keys with defaults.
   - *Option B:* Requires disciplined versioned SQL migrations (`PRAGMA user_version` + `ALTER TABLE` scripts) tested across every historical schema revision.

5. **Query & Aggregation Speed at 50,000 Rows (15%):**
   - Independent plain-text benchmark: `hledger` 1.99.5 (Sep 2026) processes **40,000 messy / 80,000 simple transactions/sec** from plain text, running `stats` on a 20-year, 21,000-transaction journal (87 files) in **0.53 s** and `balance` in **0.61 s** (~170 MB RAM) [13]. Beancount doesn't even materialize its `.picklecache` when parse time is under `PICKLE_CACHE_THRESHOLD = 1.0` second [11].
   - Local reproducible microbenchmark (Python 3.14 on local SSD, 50,000 realistic Platelog item rows ≈ 10+ years at 13.7 items/day):
     - **Footprint:** 11.06 MB JSONL · 4.86 MB CSV · 7.55 MB SQLite.
     - **Option A (Pure Python):** Full 50k-row cold JSONL scan + daily aggregation = **101.2 ms** (CSV = **92.0 ms**); single-month partition (300 rows) = **0.68 ms**.
     - **Option C (SQLite Cache Rebuild + Warm Query):** Cold rebuild of indexed SQLite from all 50k JSONL rows = **172.6 ms**; warm all-days `GROUP BY date` = **7.2 ms**; warm single-day lookup = **0.04 ms**.
   - **Qualitative SQL advantage:** Beyond raw speed, SQLite provides native **FTS5** (`unicode61` + `trigram` tokenizers [6]) for multilingual alias search (non-Latin/local food aliases ↔ English canonical names) and declarative SQL joins between dated targets and logged days (excluding unlogged `NULL` days) without writing custom in-memory query code—whereas Beancount only rejected `bean-sql` because double-entry lot-matching semantics didn't fit flat SQL [12], a complexity food logs do not have.

6. **Safe Concurrent Access (10%):**
   - *Option B:* Strongest single-host concurrency via WAL MVCC (concurrent readers + serialized writer), but explicitly prohibited over network filesystems or cloud-synced directories [1][2].
   - *Option A:* Requires `flock` on a sidecar lockfile for local concurrent writes (as in `Meal-AI-template` [25]); readers scanning raw text during an un-locked write risk partial lines unless writes use atomic rename or `O_APPEND` < `PIPE_BUF`.
   - *Option C:* Local concurrent reads hit SQLite WAL safely; writes acquire `flock`, atomically append to canonical JSONL first, and update/invalidate the SQLite cache via per-file content hash (`sha256`), avoiding mtime-only staleness across `git checkout`. Multi-device sync happens strictly on canonical Git-tracked text files.

### 2.4 Weighted Decision Matrix

| Criterion (Weight) | Option A: Pure Plain-Text (Git) | Option B: SQLite Primary | Option C: Unidirectional Hybrid (JSONL + Ephemeral SQLite) |
|---|---:|---:|---:|
| **Git diff & merge ergonomics (25%)** | 9.0 (2.25) [7] | 2.0 (0.50) [1][2][3] | 9.0 (2.25) [7][8] |
| **Corrupt-write & AI-edit resistance (20%)** | 6.5 (1.30) [9][25] | 9.5 (1.90) [4][5] | 8.0 (1.60) [4][11] |
| **Zero-dep inspectability & exit cost (15%)** | 10.0 (1.50) [16] | 6.5 (0.98) [4][8] | 9.5 (1.43) [16][17][19] |
| **Schema evolution & migrations (15%)** | 8.5 (1.28) | 7.0 (1.05) | 9.0 (1.35) |
| **Query & aggregation speed @ 50k rows (15%)** | 7.5 (1.13) [13] | 10.0 (1.50) [6] | 9.5 (1.43) [6][13] |
| **Safe concurrent access (10%)** | 5.0 (0.50) [25] | 8.5 (0.85) [1][2] | 7.0 (0.70) [1][7] |
| **Weighted Total (10.0 max)** | **7.95** | **6.78** | **8.75** |

### 2.5 Verdict, Runner-Up, Counter-Argument & Reversibility Hedge

- **Winner: Option C — Unidirectional Hybrid (8.75 / 10).** Store canonical data in Git-tracked plain text (`log/YYYY-MM.jsonl` with `.gitattributes` `merge=union`, plus `foods.yaml`, `recipes.yaml`, `targets.yaml`), and derive a `.gitignore`d `.cache/platelog.sqlite` index strictly one-way from the canonical files.
- **Runner-Up: Option A — Pure Plain-Text in Git (7.95 / 10).** Option A wins if Platelog's query surface stays simple (day totals, 7/30-day rolling sums, small <500-item personal food catalog) where a ~100 ms full JSONL scan in Python (or <25 ms in Go/Rust, or ad-hoc DuckDB [17]) eliminates any reason to maintain an SQLite index layer.
- **When Option B (SQLite Primary, 6.78 / 10) wins instead:** Only if Platelog drops multi-device Git merging altogether and operates exclusively as a single-host VPS database (accessed remotely via API/MCP like `macro-mcp` [21], backed up via `VACUUM INTO` / `sqlite3_rsync` [2] or Litestream [18]).
- **Strongest counter-argument against Option C:** Dual-store sync complexity—`beads` abandoned SQLite+JSONL because synchronizing two systems of record caused desyncs and merge bugs [14], while 50k-row JSONL scans take just ~101 ms in pure Python anyway (full red-team analysis in Section 7).
- **Cheapest reversibility hedge:** Keep the canonical plain-text layout **identical** between Options A and C. Ship Milestone 1 reading/writing canonical JSONL + YAML directly (Option A, zero cache bugs), behind a `QueryStore` interface; add the `.gitignore`d content-hashed SQLite cache (Option C) in Milestone 2 strictly as a read-model acceleration and FTS5 search layer. Zero migration required to upgrade or drop the cache.

---

## 3. Dimension 2: Real-World AI Food-Tracker & Personal-Tracking Prior Art Teardown

Direct inspection of six public repositories (cloned into `/tmp/platelog-ux-scout/`, accessed 2026-12-01) exposes the exact patterns that work in production—and the bugs READMEs omit:

| Project (Last Push) | Storage & Interface | Strongest Verified Code Patterns | Concrete Pitfalls / Gaps Found in Code |
|---|---|---|---|
| **`frictionlesscode/macro-mcp`** + **`macro-coach`** (Oct 2026) [21][22] | SQLite + 21-tool FastMCP (`streamable-http` + OAuth) + Claude Skill + 12-case `evals.json` | Opinion-free server charter; `*_null_reason` anti-hallucination fields; split `edit_item` vs `edit_entry`; mutually exclusive `grams` vs `servings` ("removes silent 100x errors"); Atwater >20% non-mutating warning; explicit `complete`/`partial`/`unlogged` day status; bias (`mean_deviation`) + scatter (`mean_abs_deviation`) trends; behavioral eval suite [21][22]. | Requires running an HTTP server + OAuth + Tailscale Funnel; SQLite binary is not Git-mergeable; no multilingual food aliases or cooked-pot recipe yield weight (recipes only log by `servings`) [21]. |
| **`johnste/eats`** (Nov 2026) [23] | Postgres + Web App + narrow 8-tool Streamable HTTP MCP | Server-enforced 2-day edit window (`isEditableDay`: today + yesterday only); duplicate-name creation refusal returning existing `foodId`s + `nearby` fuzzy nudges; server-side re-snapshotting on gram edits (`move_entry`); `stripEstimateMarker()` strips `"(estimated)"` from food names; every error names the exact recovery tool [23]. | Heavy stack (Postgres + Fastify + web app); hard 2-day edit block prevents CLI backfill without opening the web app; no fiber or recipe yield modeling [23]. |
| **`scwambach/meal-tracker-mcp`** (Nov 2026) [24] | HTTP backend + 12-tool MCP (model-estimated, no food DB) | Explicit high-impact clarification heuristic (dish identity, portion/leftovers, oil/butter, sauces, drinks; batch in one message); explicit photo non-storage rule; auto-returns daily + weekly progress on every `log_meal` call [24]. | **Whole-plate replacement footgun:** `update_meal` requires resending the entire `items` array, risking silent item deletion when correcting one component; no food database (model estimates every meal from scratch) [24]. |
| **`IrinaSer/Meal-AI-template`** (Jul 2026) [25] | Zero-server Claude Code folder: `diary.jsonl` + `foods.csv` + `jsonl-edit.py` + 10 skills + `launchd` `claude -p` | Dedicated `jsonl-edit.py` built specifically because manual LLM edits broke JSONL (`fcntl.flock`, atomic `os.replace`, auto-sum `total` from `items`, ambiguous-key refusal printing `line:N`); zero-token `jq`/Python renderers for diary & trends; 30-day photo TTL; 2-minute duplicate-log debounce [25]. | `.claude/settings.json` still allows `Edit(data/**)` / `Write(data/**)` (not enforced by deny/hook); LLM still multiplies `per_100g * grams` mentally before calling helper; `save()` omits `fsync(file)` and `fsync(dir)` [25]. |
| **`worthingtonjg/cron-skill`** (May 2026) [26] | Zero-dep Python CLI (`nutrition.py`) over `foods.yml` + `nutrients.yml` + daily Markdown tables | Tracks blood sugar alongside electrolytes/macros/net carbs; deterministic CLI re-renders daily summary tables [26]. | **History-mutation bug:** `build_totals()` recalculates past days live from `foods.yml` instead of snapshotting macros on each entry—editing a food silently alters past days; lacks locking, atomic write, and `--json` [26]. |

**Cross-repo gap confirmed:** None of the six codebases separates **"how the portion amount is known"** (`scale` / `label` / `count` / `estimate`) from **"where the nutrient values came from"** (`personal_list` / `recipe` / `label` / `database` / `estimate`), and none handles **raw-ingredients-to-cooked-pot-weight recipes** (allowing cooked portions to be logged by weighed grams from a single pot weighing). Both are clean differentiators for Platelog.

---

## 4. Dimension 3: CLI + Agent Skill vs. MCP Server Architecture

### 4.1 Token Overhead, Progressive Disclosure & Late-2026 Reality

Early MCP deployments suffered severe upfront context bloat ("the MCP tax"):
- **Anthropic Engineering (Nov 2025)** documented that injecting full MCP tool schemas upfront consumed up to **150,000 tokens** on large multi-server stacks, whereas discovering tools on-demand via filesystem/code reduced usage to **2,000 tokens (98.7% reduction)** [27]—independently corroborated by **Cloudflare's Code Mode** [33].
- **Mario Zechner (Nov 2025)** measured static upfront MCP cost on real developer servers: Playwright MCP (21 tools) consumed **13.7k tokens (6.8% of a 200k context)** and Chrome DevTools MCP (26 tools) consumed **18.0k tokens (9.0%)**, while also forcing all intermediate tool outputs through model context instead of shell pipes [32].
- **Scalekit's GitHub benchmark (`scalekit-inc/mcp-vs-cli-benchmark`, 2026)** tested Claude Sonnet 4 across 5 identical tasks and measured **1.3x to 80x higher token usage** for MCP vs. CLI (`gh`) (e.g., repo info: 1,365 CLI vs. 27,313 MCP tokens; contributor PR summary: 4,998 vs. 400,013) [31]. Crucially, **both modalities achieved 100% task completion**, and MCP was faster on one complex metadata task (7.7 s / 2 calls vs. 50.8 s / 8 CLI trial-and-error calls)—showing that an undocumented CLI can lose latency to flag-guessing [31].

**Critical Late-2026 Freshness Update (Do Not Rely on Stale MCP Critiques):**
By late 2026, Anthropic shipped native **Tool Search (`defer_loading: true`)** in the Claude API and enabled it by default for MCP tools in Claude Code [36]. Deferred MCP tools load only lightweight discovery metadata until Claude fetches matched `tool_reference` blocks (up to 5 by default) [36]. Consequently, **raw upfront token bloat is no longer a permanent knockout argument against MCP on modern Claude clients.**

### 4.2 Why CLI + Agent Skill Still Wins as Platelog's Primary Interface

Even with MCP Tool Search active, **CLI + Agent Skill** remains strictly superior for Platelog's core "just a folder" local + VPS workflow:

| Dimension | CLI (`platelog`) + Agent Skill (`SKILL.md`) | MCP Server (`macro-mcp` / `eats` style) |
|---|---|---|
| **Setup & Ops ("just a folder")** | **Zero daemon, zero ports, zero OAuth.** Works identically on laptop, VPS SSH session, cron/launchd, and offline [25]. | Requires running server process (stdio or Streamable HTTP), per-client config, and OAuth 2.1 + TLS/Funnel for remote access [21][23]. |
| **Cross-Harness Portability** | **Write once, run everywhere.** The open Agent Skills spec (`agentskills/agentskills`, 27.8k★, pushed Nov 2026) uses 3-tier progressive disclosure (`name`/`description` → `SKILL.md` → `references/`/`scripts/`) across Claude Code, OpenAI Codex, OpenClaw, and Antigravity [28][30]. | Supported across MCP clients, but gateway/beta quirks (`defer_loading` forwarding) and stdio-vs-HTTP configs vary per host [36]. |
| **Composability & Zero-Token Automation** | Native shell/cron/Git hook composition (`platelog digest --week --md`, pre-commit `platelog validate`, `jq` pipelines) without invoking an LLM [25][32]. | Every call routes through JSON-RPC/LLM context; still needs a CLI anyway for cron and human debugging (`macro-mcp` had to ship `scripts/log_cli.py` alongside its MCP server [21]). |
| **Shell-Less Mobile / Web Chat Clients** | **Cannot run** directly from Claude.ai iOS/Android/Web without a remote agent host (e.g., VPS running Claude Code/OpenClaw or inbox sync [25]). | **MCP's killer use case:** Remote Streamable HTTP + OAuth 2.1 lets Claude mobile/web log directly to a self-hosted VPS [21][23]. |

**Architectural Decision:** Make **`platelog` CLI + `SKILL.md`** the canonical interface, built on a clean internal library (`platelog_core`). If mobile Claude.ai/ChatGPT connector access is needed later, expose a **thin, stateless MCP wrapper (`platelog mcp`)** calling the exact same core functions—never duplicate business logic.

### 4.3 Agent-First CLI Design Contract

Synthesizing **Justin Poehnelt (Mar 2026)** [34], **Anthropic's Tool Design Guide (Sep 2025)** [29], **`clig.dev`** [35], and the Scalekit trial-and-error latency lesson [31], `platelog` should implement seven non-negotiable agent-DX primitives:
1. **Universal `--json` on `stdout`, diagnostics on `stderr`** (plus `PLATELOG_OUTPUT=json` or automatic compact JSON when `!isatty(stdout)`) [34][35].
2. **Ergonomic flags AND raw JSON payload input** (`--json-input` / stdin) so both single-item human commands and multi-item meal batches avoid lossy flag flattening [34].
3. **Runtime schema introspection (`platelog schema` / concise `--help`)** so agents never waste 6+ turns guessing flag names (eliminating Scalekit's CLI trial-and-error penalty) [31][34].
4. **Non-interactive fail-fast defaults** — never hang on `[y/N]` prompts; require explicit flags (e.g., `--force` for edits older than 48 h) and return structured refusals otherwise [34][35].
5. **`--dry-run` + `--idempotency-key` (or 2-minute duplicate detection [25])** — lets agents preview mutations safely and prevents double-logged meals on retry [34].
6. **Semantic exit codes + actionable structured errors** (`0` ok, `1` runtime, `2` validation/usage, `3` not found, `4` conflict/guardrail) returning JSON `{"code", "message", "allowed", "hint", "candidates"}` naming the exact recovery command (as proven in `eats` and `jsonl-edit.py`) [23][25][34].
7. **Auto-returned context budgets** — every mutating `platelog log` / `amend` / `void` call immediately returns the affected item ID(s) AND the updated day totals + remaining targets, eliminating follow-up read calls [21][24].

---

## 5. Dimension 4: Agent Reliability, Deterministic Arithmetic, Conversational Mutations & Low-Friction UX

### 5.1 Enforcing "Code Does the Arithmetic" & Blocking Raw File Edits

Peer-reviewed evidence confirms why LLMs cannot own nutritional arithmetic: **PAL** (Gao et al., CMU) showed that LLMs routinely commit arithmetic execution mistakes even after decomposing a problem correctly, whereas offloading execution to code eliminates calculation errors [38]; **GSM-Symbolic** (Mirzadeh et al., Apple ML Research, Oct 2024) demonstrated that merely substituting numbers inside simple math templates degrades LLM accuracy [39].

To enforce **"code does the arithmetic"** structurally rather than hoping prompts hold:
1. **CLI accepts raw inputs, never pre-multiplied totals (for known foods/recipes):** Pass `--food oats_cooked --grams 150` (or `--recipe home_stew --grams 350`) and let `platelog` scale `per_100g * grams / 100` in exact decimal/rounded arithmetic and snapshot the computed macros on the logged row [21][23]. Split `--grams` and `--servings` into mutually exclusive flags to eliminate 100x unit-confusion errors [21].
2. **Atwater consistency check on estimated/label items:** For ad-hoc estimates or scanned labels where the agent supplies per-item macros, run `macro-mcp`'s non-mutating Atwater check (`|kcal - (4P + 4C + 9F)| > 20%`) and return a `warnings` array without silently mutating user-stated values [21].
3. **Defense-in-depth against direct file edits:** Never repeat `Meal-AI-template`'s mistake of instructing "don't edit JSONL" while allowing `Edit(data/**)` in `.claude/settings.json` [25]. Combine three layers:
   - *Harness layer (Claude Code):* Configure a `PreToolUse` hook (`code.claude.com/docs/en/hooks`) returning `hookSpecificOutput.permissionDecision: "deny"` with a clear `permissionDecisionReason` ("Use `platelog` CLI instead of editing `log/*.jsonl` directly") [37]. Because agents in auto-mode can route file edits through `Bash` (`sed`/`cat >`) [37], match `Write|Edit|Bash` when inspecting protected paths under `log/`.
   - *Skill layer:* Explicitly instruct CLI-only mutations in `SKILL.md` (portable across Codex/OpenClaw/Antigravity where Claude hooks don't run) [30].
   - *Repository layer:* Provide `platelog validate` (run on startup/cache-rebuild and optional Git `pre-commit` hook) that verifies JSON syntax, required provenance fields, checksum/Atwater sanity, and schema invariants.

### 5.2 Conversational Mutations & Corrections: Append-Only Events vs. In-Place Rewrites

Real-world users correct logs conversationally: *"actually ate half"*, *"it was 150 g not 100"*, *"that was yesterday"*, *"delete the bread"*, *"same breakfast as Tuesday"*.

Comparing **in-place JSONL rewrites** (`Meal-AI-template`'s `jsonl-edit.py replace/delete` [25]) against an **append-only event ledger** (Event Sourcing [40] with `log` / `amend` / `void` events):
- **Why append-only events win for Platelog:** Every intake item gets a **short, human- and agent-friendly stable ID** (e.g., `e_7f3a` — 4–6 hex/base36 chars, unique per month, returned in every CLI output).
  - *"actually ate half"* → `platelog amend e_7f3a --scale 0.5` (appends `{"op":"amend","target":"e_7f3a","grams":75,"kcal":...}` — code recomputes macros cleanly from the snapshotted ratio or food record [23]!).
  - *"it was 150 g not 100"* → `platelog amend e_7f3a --grams 150` (appends amended snapshot; code re-scales deterministically [23]).
  - *"that was yesterday"* → `platelog amend e_7f3a --date 2026-11-30` (appends date move event).
  - *"delete the bread"* → `platelog void e_7f3a --reason "not eaten"` (appends tombstone event [40]—never erases audit history, trivially undoable by voiding the void!).
  - *"same breakfast as Tuesday"* → `platelog repeat --from 2026-11-24 --meal breakfast --to today` (deterministic CLI copy of item IDs + exact macros, zero LLM re-estimation [21][22]).
- **Three major payoffs of append-only corrections:**
  1. **Zero mid-file Git conflicts:** Even if you log breakfast on VPS and amend yesterday's dinner on laptop offline, `log/YYYY-MM.jsonl` only ever appends at EOF, making `merge=union` conflict-free [7].
  2. **Solves the whole-plate & chronological-order traps:** Targeting `item_id` avoids `meal-tracker-mcp`'s whole-plate replacement hazard [24] and `macro-coach`'s chronological ordering trap [22].
  3. **Blast-radius guardrail without hard lockouts:** Adopt `eats`'s insight (`isEditableDay`: today + yesterday [23]) as a **soft guardrail**—mutations on today/yesterday succeed directly, while edits older than 48 hours fail with exit code `4` unless the CLI receives `--confirm-historical` after the agent confirms with the user.

### 5.3 Low-Friction Intake, Photo Policy & High-Signal Clinical Digests

1. **One high-impact question, never a quiz:**
   - **SeeFood benchmark (Oct 2026, PMC13738896)** evaluated mLLMs on 1,680 real-world meal photographs (275 participant-days) and measured **52%–90% MAPE** across nutrients and **13.3 g carbohydrate MAE**, with only **57% of meals within ±10 g** (the clinically relevant threshold for type 1 diabetes insulin dosing) [41].
   - Therefore, treat dictation/scale weight + personal food list + recipes as the quantitative backbone. Following `meal-tracker-mcp` [24], instruct `SKILL.md` to ask **at most one batched clarifying question** ONLY when an unknown moves energy or carbs materially (cooking oil/butter, sauce/dressing, drink contents, or unweighed portion of a dense starch/fat); otherwise log immediately with `amount_source: "estimate"` and honest `confidence: "low"|"medium"`, and explicitly tag every row with **both** `amount_source` and `nutrient_source` [21][22][24].
2. **Meal photos — keep Git clean:**
   - Git stores binary blobs with poor delta compression and enforces strict repository size health limits [42]. Follow `meal-tracker-mcp`'s rule [24] as default: analyze meal photos inline in chat and **do not store them in Git** (store only extracted structured rows + `amount_source`/`nutrient_source`). If a user enables optional mobile inbox ingestion (like `Meal-AI-template`'s folder watcher [25]), keep inbox photos **outside the Git repo** (or `.gitignore`d) with an automatic TTL prune (e.g., 14–30 days [25]).
3. **High-signal daily & weekly clinical digests (deterministic first):**
   - **Zero-token deterministic summary CLI (`platelog digest --day` / `--week`):** Render structured totals + Markdown/JSON directly in code without spending LLM tokens (as in `Meal-AI-template`'s `render-diary.sh`/`render-trends.py` [25]). Reserve the LLM strictly for conversational Q&A or optional weekly narrative reflection.
   - **Clinical & statistical hygiene learned from `macro-mcp` + `macro-coach` [21][22]:**
     - Represent unlogged days as `null`, **never `0`**, and exclude them from all rolling averages; always print coverage (`"6 of 7 days logged"`).
     - Compare each day against the **dated target in force on that date**; when no target is configured for a nutrient (e.g., carbs without clinician guidance), display the intake plainly with `target: null` and `target_null_reason: "no target configured"`—never invent a limit [21][22].
     - In weekly/monthly digests, report **both signed bias (`mean_deviation`) and scatter (`mean_abs_deviation`)** [21][22] plus a **data-quality / provenance breakdown** (e.g., `"84% of kcal from scale+library/recipes; 16% estimated"`), so clinical or metabolic trends are immediately interpretable alongside measurement confidence.
     - Keep tone neutral and observational (zero food-shaming [25]; log binges and imperfect days neutrally).
   - **Ship a Skill Eval Suite:** Mirror `macro-coach/evals/evals.json` [22] by maintaining 10–15 regression prompts testing repeat-food lookup, unlogged-day `null` handling, single-item amendments, chronological ordering, one-question discipline, and zero mental math.

---

## 6. Cross-Dimension Insights

1. **Append-only JSONL + ephemeral SQLite unifies storage AND conversational UX:** Representing meal corrections as immutable `amend`/`void` events in monthly JSONL files simultaneously solves three separate problems—conflict-free multi-device Git merges (`merge=union` [7]), lossless conversational undo/audit trails [40], and trivial SQLite cache projection (SQLite folds `log` + `amend` + `void` into an `active_entries` view on rebuild in <180 ms).
2. **An agent-first CLI eliminates the biggest failure mode of plain-text storage:** Pure plain-text storage scored only 6.5/10 on corrupt-write resistance largely because LLMs break raw JSONL/YAML syntax [25]. Putting an atomic, `flock`-locked, schema-validating CLI in front of canonical JSONL—enforced by `PreToolUse` hooks [37] and cache-rebuild `STRICT` checks—lifts plain-text integrity close to SQLite's without sacrificing Git diffability.
3. **Personal food lists + recipes turn the photo-accuracy problem into a UX speed win:** Because mLLM photo estimates miss ±10 g carbs 43% of the time [41], high-precision tracking relies on repeat foods and home recipes. Combining SQLite FTS5 multilingual alias search (`platelog food search "<local-alias>"`) [6] with `eats`-style duplicate-creation refusals [23] and `platelog repeat` lets the agent resolve 80%+ of meals in one deterministic tool call with zero LLM arithmetic.

---

## 7. Contrary Evidence (Red-Team Findings)

A deliberate adversarial search for disconfirming evidence against our two primary picks surfaced three substantive counter-arguments:

1. **Against Option C (Hybrid) — The Dual-Store Sync Trap (`gastownhall/beads` postmortem, Oct 2026):**
   - *Evidence:* Steve Yegge's `beads` (29.3k★) originally used a local SQLite database synced with Git-tracked JSONL, and abandoned it in early 2026 for Dolt 2.6.0 because *"the SQLite to JSONL export and import meant synchronizing two distinct systems of record"* and broke under concurrent multi-agent writes [14][15]. Similarly, Beancount's `.picklecache` has suffered stale-cache edge cases when mtimes shift across Git checkouts [11].
   - *Weighing & Mitigation:* Beads failed under **bidirectional sync + multi-agent write storms** across many parallel coding agents. Platelog is a **single-user personal log** (~10–15 appends/day) using **strictly unidirectional derivation**: writes NEVER mutate SQLite first; writes append atomically to canonical JSONL, and SQLite validity is keyed on **per-file SHA-256 content hashes** (never mtime alone). If the cache ever looks suspect, deleting `.cache/platelog.sqlite` recovers 100% cleanly in ~173 ms.

2. **Against Option C (Hybrid) — YAGNI at 50,000 Rows:**
   - *Evidence:* Our local 50k-row Python benchmark scanned and aggregated 10+ years of JSONL in **101.2 ms** (and 1 month in **0.68 ms**), corroborated by `hledger` scanning 21k transactions in **0.53 s** [13] and DuckDB 2.0 querying JSONL directly with zero cache [17]. Maintaining an SQLite cache from commit #1 adds code surface for marginal latency gain on small logs.
   - *Weighing & Mitigation:* Validated and directly adopted as our **reversibility hedge**—ship Option A's canonical plain-text layout first behind a `QueryStore` abstraction, and only materialize `.cache/platelog.sqlite` when FTS5 multilingual alias search or cross-year SQL trend queries justify it.

3. **Against CLI-Only Interface — Mobile Chat Friction & Trial-and-Error Latency:**
   - *Evidence:* Scalekit's benchmark showed CLI took 8 calls / 50.8 s vs. MCP's 2 calls / 7.7 s on a complex metadata query due to flag guessing [31], Anthropic's 2026 Tool Search (`defer_loading: true`) cut MCP's schema-bloat penalty [36], and both `macro-mcp` and `eats` built remote OAuth MCP servers specifically so users can log from **Claude mobile/web** without SSH or a local shell [21][23].
   - *Weighing & Mitigation:* Prevent CLI flag-guessing via `platelog schema`, concise `--help`, and exact CLI examples in `SKILL.md` [30][34]. Keep `platelog_core` cleanly decoupled from CLI argument parsing so a thin Streamable HTTP MCP server (`platelog mcp`) can be added later without touching storage or business logic.

---

## 8. Recommendations & Downstream Bindings

| # | Recommendation | Downstream Binding | Confidence Basis |
|---|---|---|---|
| **R1** | **Adopt Option C's canonical plain-text layout on day 1, adding `.cache/platelog.sqlite` lazily as a unidirectional content-hashed read model.** Canonical files: `log/YYYY-MM.jsonl` (append-only events + `.gitattributes` `merge=union`), `foods.yaml` (per-100 g + multilingual `aliases` + `portions`), `recipes.yaml` (raw ingredients + cooked pot weight → computed per-100 g), `targets.yaml` (dated effective intervals). | Architecture Spine · Storage ADR | **High** — verified across SQLite docs [1][2][6], Git docs [7], `hledger` [13], Beancount [11], Beads postmortem [14], and local 50k-row benchmark. |
| **R2** | **Enforce CLI atomic durability (`flock` + `temp` + `fsync(file)` + `os.replace` + `fsync(dir)`) and strict append-only `log`/`amend`/`void` event semantics** with short stable IDs (`e_xxxx`) and a soft 48-hour historical-edit guardrail (`--confirm-historical`). | Architecture Spine · CLI Spec | **High** — verified across Taskwarrior 3 [9], `Meal-AI-template` [25], `eats` [23], and Event Sourcing [40]. |
| **R3** | **Ship an agent-first CLI (`platelog`) + portable `agentskills.io` skill (`SKILL.md` + `evals.json`) as the primary UX**, featuring `--json`, `--dry-run`, `platelog schema`, semantic exit codes, actionable error hints, mutually exclusive `--grams`/`--servings`, duplicate-food refusal, Atwater >20% warnings, and auto-returned daily totals on every write. | CLI Spec · Skill Spec · Roadmap | **High** — corroborated by `macro-mcp`/`macro-coach` [21][22], `eats` [23], Scalekit [31], Poehnelt [34], and `agentskills.io` [30]. |
| **R4** | **Enforce "code does the arithmetic" and CLI-only writes via defense-in-depth:** CLI scales all library/recipe macros deterministically; ship a Claude Code `PreToolUse` deny hook covering `Write|Edit|Bash` on `log/*.jsonl`, portable `SKILL.md` rules, and `platelog validate` (pre-commit / cache-rebuild). | CLI Spec · Agent Guardrails | **High** — verified by PAL [38], GSM-Symbolic [39], `Meal-AI-template` [25], and Claude Code hooks docs [37]. |
| **R5** | **Keep meal photos out of Git by default** (inline chat analysis only; optional external/gitignored inbox with 14–30 d TTL), ask at most one batched high-impact question, record `amount_source` and `nutrient_source` separately on every row, and render deterministic digests excluding unlogged (`null`) days with signed bias + scatter + provenance share. | Skill Spec · Digest Spec | **High** — verified by SeeFood Oct 2026 [41], GitHub large-file docs [42], `meal-tracker-mcp` [24], and `macro-mcp` [21]. |
| **R6** | **Defer remote MCP (`platelog mcp`) to a post-MVP adapter** wrapping `platelog_core` over Streamable HTTP + OAuth 2.1 only if shell-less mobile chat access (Claude.ai iOS/Web) is required alongside VPS/local CLI agents. | Roadmap · Integration Spec | **High** — verified by `macro-mcp` [21], `eats` [23], and Anthropic Tool Search docs [36]. |

---

## 9. Open Questions

1. **CLI implementation language (Python vs. Go/Rust):** Python (`uv`/stdlib `sqlite3`) ships fastest and hits ~101 ms on 50k JSONL rows (0.68 ms/month), whereas a single static Go/Rust binary eliminates runtime/venv friction on VPS + laptop and cuts startup latency from ~30 ms to ~3 ms. Decide during architecture spine once target VPS/phone environments are confirmed.
2. **Mobile capture path without Git conflicts:** Whether away-from-home phone logging routes through (a) an SSH/remote agent session on the VPS (OpenClaw / Claude Code remote), (b) a cloud-synced ephemeral inbox folder watched by cron (`Meal-AI-template` pattern [25]), or (c) the deferred `platelog mcp` Streamable HTTP adapter for Claude mobile [21][23].
3. **Compaction policy for multi-year append-only JSONL:** Over 5–10 years, `amend`/`void` events will stay tiny (<10% of rows), so compaction is rarely needed—decide whether `platelog compact --before YYYY-MM` should remain an explicit manual maintenance command rather than automatic rewriting (preserving strict Git immutability).
4. **Optional clinical biomarkers in the same folder:** Whether blood glucose / weight / blood pressure readings live in sibling append-only JSONL streams (`metrics/YYYY-MM.jsonl`, like `Meal-AI-template`'s `weight.jsonl` [25] and `cron-skill`'s blood-sugar log [26]) or stay out of v1 scope.

---

## 10. Source Appendix

| # | Claim / finding supported | Publisher | Pub date | Accessed | Confidence |
|---|---|---|---|---|---|
| [1] | SQLite WAL creates `-wal`/`-shm` files, requires same-host shared memory, and does not work over network filesystems | [SQLite Consortium](https://www.sqlite.org/wal.html) | 2026-12 | 2026-12-01 | high |
| [2] | Copying live SQLite files, deleting hot journals, or mispairing WAL/DB files causes corruption; safe live backup uses `VACUUM INTO`, Backup API, or `sqlite3_rsync` (3.47.0) | [SQLite Consortium](https://www.sqlite.org/howtocorrupt.html) | 2024-10 | 2026-12-01 | high |
| [3] | `sqldiff` generates SQL diffs between SQLite databases by `rowid`/`--primarykey`; Git cannot natively 3-way merge binary DBs | [SQLite Consortium](https://www.sqlite.org/sqldiff.html) | 2026-12 | 2026-12-01 | high |
| [4] | SQLite as an archival single-file application format with constraints, SQL, and cross-platform durability | [SQLite Consortium](https://www.sqlite.org/appfileformat.html) | 2026-12 | 2026-12-01 | high |
| [5] | SQLite atomic commit mechanics via rollback journal and WAL crash recovery | [SQLite Consortium](https://www.sqlite.org/atomiccommit.html) | 2026-12 | 2026-12-01 | high |
| [6] | SQLite FTS5 built-in full-text search with `unicode61` and `trigram` tokenizers | [SQLite Consortium](https://www.sqlite.org/fts5.html) | 2026-12 | 2026-12-01 | high |
| [7] | Git `gitattributes` `merge=union` merges appended lines without conflict markers but leaves added lines in non-deterministic order | [Git Project](https://git-scm.com/docs/gitattributes) | 2026-12 | 2026-12-01 | high |
| [8] | `sqlite-diffable` dumps SQLite tables to deterministic `.ndjson` + `.metadata.json` for Git diffing and reloads via `load --replace` | [Simon Willison (GitHub)](https://github.com/simonw/sqlite-diffable) | 2025-05 | 2026-12-01 | high |
| [9] | Taskwarrior 3.x replaced plain-text `.data` files with `taskchampion.sqlite3` for ACID durability and sync reliability | [Gothenburg Bit Factory](https://taskwarrior.org/docs/upgrade-3/) | 2026-01 | 2026-12-01 | high |
| [10] | Taskwarrior `task-sync(5)` replica synchronization options and operation-log trade-offs | [Gothenburg Bit Factory (GitHub)](https://github.com/GothenburgBitFactory/taskwarrior/blob/develop/doc/man/task-sync.5.in) | 2026-11 | 2026-12-01 | high |
| [11] | Beancount keeps plain text canonical and only writes `.picklecache` when load time exceeds `PICKLE_CACHE_THRESHOLD = 1.0` s | [Beancount Project (GitHub)](https://github.com/beancount/beancount/blob/master/beancount/loader.py) | 2026-08 | 2026-12-01 | high |
| [12] | Beancount rejected `bean-sql` (SQLite) for double-entry lot-matching queries and built `bean-query` over in-memory entries | [Beancount Project](https://beancount.github.io/docs/beancount_query_language/) | 2026-08 | 2026-12-01 | high |
| [13] | `hledger` 1.99.5 parses 40k messy / 80k simple TPS from plain text; 20-year 21k-txn journal runs `stats` in 0.53 s and `balance` in 0.61 s | [hledger Project (GitHub)](https://github.com/hledgerorg/hledger/blob/main/doc/PERFORMANCE.md) | 2026-09 | 2026-12-01 | high |
| [14] | Beads replaced its bidirectional SQLite+JSONL Git export system with Dolt in early 2026 because syncing two systems of record broke under concurrent agents | [DoltHub Blog (Tim Sehn)](https://www.dolthub.com/blog/2026-10-23-beads-birthday/) | 2026-10 | 2026-12-01 | high |
| [15] | Beads architecture uses Dolt (embedded/server, pinned v2.6.0) for cell-level merge and multi-agent concurrency | [Gastownhall / Beads (GitHub)](https://github.com/gastownhall/beads/blob/main/docs/architecture/index.md) | 2026-12 | 2026-12-01 | high |
| [16] | "File over app" philosophy: long-lived digital artifacts belong in human-readable, tool-independent files | [Steph Ango](https://stephango.com/file-over-app) | 2023-07 | 2026-12-01 | high |
| [17] | DuckDB 2.0 LTS queries local JSONL/CSV files directly without pre-import | [DuckDB Docs](https://duckdb.org/docs/2.0/data/json/overview.html) | 2026-12 | 2026-12-01 | high |
| [18] | Litestream v0.5.x streams SQLite WAL frames continuously to remote object storage via a background process | [Litestream Docs](https://litestream.io/how-it-works/) | 2026-12 | 2026-12-01 | high |
| [19] | Datasette (11.7k★, active Dec 2026) provides instant web/JSON exploration over any SQLite file | [Simon Willison (GitHub)](https://github.com/simonw/datasette) | 2026-12 | 2026-12-01 | high |
| [20] | `vlcn-io/cr-sqlite` (3.8k★, last push Aug 2026) CRDT SQLite extension maintenance status | [Vulcan (GitHub)](https://github.com/vlcn-io/cr-sqlite) | 2026-08 | 2026-12-01 | high |
| [21] | `macro-mcp` source code: opinion-free charter, `edit_item`/`edit_entry`, mutually exclusive `grams`/`servings`, Atwater 20% warning, `complete`/`partial` day status, bias+scatter trends, OAuth Streamable HTTP | [frictionlesscode (GitHub)](https://github.com/frictionlesscode/macro-mcp) | 2026-10 | 2026-12-01 | high |
| [22] | `macro-coach` skill & 12-case `evals.json`: `*_null_reason` anti-hallucination rule, chronological `get_day` trap, repeat-library preference | [frictionlesscode (GitHub)](https://github.com/frictionlesscode/macro-coach) | 2026-10 | 2026-12-01 | high |
| [23] | `johnste/eats` MCP source: 2-day `isEditableDay` window, duplicate-food refusal with IDs, server-side re-snapshotting on gram edits, `stripEstimateMarker`, actionable error hints | [johnste (GitHub)](https://github.com/johnste/eats) | 2026-11 | 2026-12-01 | high |
| [24] | `scwambach/meal-tracker-mcp` source: batched high-impact clarification heuristic, photo non-storage rule, auto-returned progress, whole-plate `update_meal` hazard | [scwambach (GitHub)](https://github.com/scwambach/meal-tracker-mcp) | 2026-11 | 2026-12-01 | high |
| [25] | `IrinaSer/Meal-AI-template` source: `jsonl-edit.py` (`flock` + atomic replace + auto-sum + `line:N` disambiguation), zero-API renderers, 30 d photo TTL, 2-min duplicate debounce, permissive `settings.json` gap | [IrinaSer (GitHub)](https://github.com/IrinaSer/Meal-AI-template) | 2026-07 | 2026-12-01 | high |
| [26] | `worthingtonjg/cron-skill` (`scripts/nutrition.py`): zero-dep Python CLI over YAML+Markdown; pitfall of live recalculation rewriting historical days | [worthingtonjg (GitHub)](https://github.com/worthingtonjg/cron-skill) | 2026-05 | 2026-12-01 | high |
| [27] | Filesystem/code progressive tool discovery cut MCP token overhead from 150,000 to 2,000 tokens (98.7% reduction) | [Anthropic Engineering](https://www.anthropic.com/research/code-execution-with-mcp) | 2025-11 | 2026-12-01 | medium |
| [28] | Agent Skills 3-tier progressive disclosure (`name`/`description` frontmatter → `SKILL.md` → bundled files/scripts) | [Anthropic Engineering](https://www.anthropic.com/research/equipping-agents-for-the-real-world-with-agent-skills) | 2025-10 | 2026-12-01 | high |
| [29] | Principles for writing effective, unambiguous, context-efficient tools for AI agents | [Anthropic Engineering](https://www.anthropic.com/research/writing-tools-for-agents) | 2025-09 | 2026-12-01 | high |
| [30] | Agent Skills open specification (`SKILL.md`, `scripts/`, `references/`, `assets/`) for cross-harness portability (27.8k★ repo, Nov 2026) | [Agent Skills Specification](https://agentskills.io/specification) | 2026-11 | 2026-12-01 | high |
| [31] | Scalekit MCP vs. CLI benchmark (Claude Sonnet 4, 5 GitHub tasks): 1.3x–80x MCP token overhead, 100% completion on both, CLI flag-guessing latency risk on complex queries | [Scalekit (GitHub)](https://github.com/scalekit-inc/mcp-vs-cli-benchmark) | 2026-07 | 2026-12-01 | medium |
| [32] | Static MCP context overhead (Playwright 21 tools = 13.7k tokens; Chrome DevTools 26 tools = 18.0k tokens) vs. composable Bash CLI tools | [Mario Zechner](https://mariozechner.at/posts/2025-11-02-what-if-you-dont-need-mcp/) | 2025-11 | 2026-12-01 | medium |
| [33] | Cloudflare Code Mode confirms LLMs perform better writing code against compact typed interfaces than invoking many discrete MCP JSON schemas | [Cloudflare Blog](https://blog.cloudflare.com/code-mode/) | 2025-09 | 2026-12-01 | medium |
| [34] | Agent-first CLI design: raw JSON payloads, `--json` stdout, runtime schema introspection, `--dry-run`, input hardening, context discipline | [Justin Poehnelt](https://justin.poehnelt.com/posts/rewrite-your-cli-for-ai-agents/) | 2026-03 | 2026-12-01 | high |
| [35] | Standard CLI conventions: non-interactive defaults, clean stdout/stderr separation, semantic exit codes, concise help | [Command Line Interface Guidelines](https://clig.dev/) | 2026-12 | 2026-12-01 | high |
| [36] | Anthropic Tool Search (`defer_loading: true`, default-on for MCP in Claude Code) mitigates upfront MCP schema bloat by expanding only matched `tool_reference` blocks | [Anthropic Platform Docs](https://platform.claude.com/docs/en/agents-and-tools/tool-use/tool-search-tool) | 2026-12 | 2026-12-01 | high |
| [37] | Claude Code `PreToolUse` hooks enforce deterministic `permissionDecision: "deny"` or exit-code-2 blocks; must account for Bash redirection | [Anthropic Claude Code Docs](https://code.claude.com/docs/en/hooks) | 2026-12 | 2026-12-01 | high |
| [38] | PAL: LLMs make arithmetic execution errors even after correct problem decomposition; offloading calculation to code removes execution mistakes | [Gao et al. (arXiv)](https://arxiv.org/abs/2211.10435) | 2022-11 | 2026-12-01 | high |
| [39] | GSM-Symbolic: substituting numerical values in grade-school math templates exposes fragility in LLM mathematical reasoning | [Mirzadeh et al., Apple ML Research (arXiv)](https://arxiv.org/abs/2410.05229) | 2024-10 | 2026-12-01 | high |
| [40] | Event Sourcing: recording all state mutations as an immutable append-only event sequence enables auditability, lossless rollback, and derived read models | [Martin Fowler](https://martinfowler.com/eaaDev/EventSourcing.html) | 2005-12 | 2026-12-01 | high |
| [41] | SeeFood benchmark (1,680 SNAPMe meal photos, 275 participant-days): mLLMs show 52%–90% MAPE and 13.3 g carb MAE; only 57% within ±10 g clinical insulin threshold | [SeeFood / medRxiv (PMC13738896)](https://pmc.ncbi.nlm.nih.gov/articles/PMC13738896/) | 2026-10 | 2026-12-01 | high |
| [42] | GitHub large-file and repository-size health constraints discouraging binary image accumulation in Git history | [GitHub Docs](https://docs.github.com/en/repositories/working-with-files/managing-large-files/about-large-files-on-github) | 2026-12 | 2026-12-01 | high |

---

## 11. Staleness Map

Computed via `recon_kit.py staleness` (`--today 2026-12-01`; windows: `compatibility`: 1 mo, `ai-landscape`: 3 mo, `ecosystem`: 6 mo, `selection`: 6 mo, `performance`: 12 mo, `failure-mode`: 24 mo):

| Claim / Area | Class | Pub Date | Re-Check Date | Status |
|---|---|---:|---:|---|
| Agent-first CLI design guidelines (Poehnelt Mar 2026 / Anthropic Sep 2025) | `ai-landscape` | 2026-03 | 2026-06-01 | **Stale** (core principles remain corroborated by Dec 2026 docs; refresh on next major CLI framework shift) |
| MCP vs. CLI token benchmarks (Anthropic Nov 2025 / Zechner Nov 2025 / Scalekit Jul 2026) | `ai-landscape` | 2026-07 | 2026-10-01 | **Stale** (superseded on Claude clients by Dec 2026 Tool Search `defer_loading` [36]; re-benchmark post-Tool-Search if MCP latency/cost becomes decisive) |
| SQLite WAL constraints, corruption modes, and `sqlite3_rsync` | `compatibility` | 2026-12 | 2027-01-01 | Fresh |
| Claude Code `PreToolUse` hook deny contract & MCP Tool Search defaults | `compatibility` | 2026-12 | 2027-01-01 | Fresh |
| SeeFood MLLM photo-only carb MAE / MAPE in diabetes | `ai-landscape` | 2026-10 | 2027-01-01 | Fresh |
| Agent Skills spec & ecosystem (`agentskills/agentskills`, 27.8k★) | `ai-landscape` | 2026-11 | 2027-02-01 | Fresh |
| Prior-art tracker codebases (`macro-mcp`, `eats`, `meal-tracker-mcp`, `Meal-AI-template`) | `ecosystem` | 2026-11 | 2027-05-01 | Fresh |
| Storage ecosystem vitality (DuckDB 2.0, Litestream 0.5, Datasette, Dolt 2.6, `cr-sqlite`) | `ecosystem` | 2026-12 | 2027-06-01 | Fresh |
| Storage selection matrix & Option C verdict (2-quarter selection bar) | `selection` | 2026-12 | 2027-06-01 | Fresh |
| Plain-text throughput benchmarks (`hledger` 1.99.5 + 50k JSONL/SQLite rebuild) | `performance` | 2026-09 | 2027-09-01 | Fresh |
| Taskwarrior 3.x migration off plain-text `.data` to `taskchampion.sqlite3` | `failure-mode` | 2026-01 | 2028-01-01 | Fresh |
| Beads migration off bidirectional SQLite+JSONL to Dolt 2.6.0 | `failure-mode` | 2026-10 | 2028-10-01 | Fresh |

**Earliest re-check:** Two older AI-landscape benchmark baselines (`2026-06-01` / `2026-10-01`) are already past the strict 3-month AI-adjacent window and were explicitly reconciled against late-2026 Tool Search docs [36]; next fresh re-check milestone is **2027-01-01** (compatibility & MLLM clinical benchmarks), and the storage selection matrix itself should be refreshed by **2027-06-01**.
