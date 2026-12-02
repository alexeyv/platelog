# Digest: Dimension 2 — Real-World AI Food-Tracker & Personal-Tracking Prior Art Teardown

**Accessed:** 2026-12-01  
**Method:** Direct source-code inspection of 6 public repositories cloned into `/tmp/platelog-ux-scout/`: `frictionlesscode/macro-mcp`, `frictionlesscode/macro-coach`, `johnste/eats`, `scwambach/meal-tracker-mcp`, `IrinaSer/Meal-AI-template`, and `worthingtonjg/cron-skill`.

## Project-by-Project Evidence

### 1. `frictionlesscode/macro-mcp` + `frictionlesscode/macro-coach` (pushed 2026-10-27)
- **URLs:** https://github.com/frictionlesscode/macro-mcp ; https://github.com/frictionlesscode/macro-coach
- **Storage & Interface:** SQLite + FastMCP (`streamable-http`, 21 tools) paired with a dedicated Claude Skill (`SKILL.md` + 12-case `evals/evals.json`).
- **Key verified patterns in code:**
  - *Strict opinion-free server charter (`server.py:13-17`):* Server stores numbers and computes stats/charts; LLM owns goals, cadence, and TDEE.
  - *Explicit `*_null_reason` anti-hallucination contract (`SKILL.md:95-114`, `server.py:303-326`):* Every nullable field returns a machine-readable reason explaining the *data state*, preventing the model from hallucinating missing features or fabricating averages.
  - *Item-level vs. entry-level mutations (`server.py:185-239`, `foods.py:95-100`):* Separate `edit_item(item_id)` / `delete_item(item_id)` and `edit_entry(entry_id)` / `delete_entry(entry_id)` let one component be fixed without re-sending or re-estimating the whole plate.
  - *Eliminating unit ambiguity (`foods.py:158-165`):* Split `log_from_library` into mutually exclusive `grams` vs `servings` parameters ("removes a class of silent 100x errors, which matter more here than signature brevity").
  - *Atwater sanity check (`foods.py:36,64-77`):* Flags >20% divergence between stated `kcal` and `4P+4C+9F` as a non-mutating warning ("Stored as given").
  - *Day completeness & bias-vs-scatter trends (`server.py:242-251,384-406`):* Explicit `complete`/`partial`/`unlogged` status; unlogged days return `null` (never `0`); trends suppress below minimum complete days and report signed `mean_deviation` (bias) separately from `mean_abs_deviation` (scatter).
  - *Chronological ordering warning (`SKILL.md:154-157`, `evals.json` #12):* Warns the agent that `get_day` is ordered chronologically, not by insertion order, so edits must match by `entry_id`/`item_id`.

### 2. `johnste/eats` (pushed 2026-11-26)
- **URL:** https://github.com/johnste/eats (`apps/api/src/routes/mcp.ts`)
- **Storage & Interface:** PostgreSQL + web app + deliberately narrow 8-tool Streamable HTTP MCP server (`search_foods`, `log_food`, `get_day`, `move_entry`, `set_portions`, `find_duplicates`, `merge_foods`, `delete_entry`).
- **Key verified patterns in code:**
  - *2-day edit blast-radius guardrail (`mcp.ts:75-83,371-374,670-684`):* `isEditableDay()` restricts agent reads/writes/moves/deletes to `today` and `yesterday` ("beyond it, a confident edit is a guess, and a guess that rewrites a week-old day is worse than no edit at all").
  - *Anti-duplicate refusal with recovery hints (`mcp.ts:451-484`):* If `log_food` is called by name when an exact match exists, it refuses (`isError: true`), prints matching `foodId`s, and requires `createNew: true` to override; on creation it also surfaces `nearby` fuzzy matches.
  - *Server-side re-snapshotting on gram edits (`mcp.ts:687-695`):* `move_entry(entryId, grams)` recalculates macros deterministically via `snapshotFor(row.food, grams)` — the LLM never multiplies per-100g numbers.
  - *Name hygiene (`mcp.ts:421-425`):* `stripEstimateMarker()` removes `"(estimated)"` text from names and sets `estimated: true`.
  - *Actionable refusal messages (`mcp.ts:435,444-449,530-541,667`):* Every error tells the model the exact recovery tool (`Try search_foods`, `Use set_portions`, `Try get_day`).

### 3. `scwambach/meal-tracker-mcp` (pushed 2026-11-29)
- **URL:** https://github.com/scwambach/meal-tracker-mcp (`src/mcp.ts`)
- **Storage & Interface:** HTTP backend + 12-tool MCP server; model estimates macros directly (no food DB).
- **Key verified patterns & pitfalls in code:**
  - *High-impact clarification heuristic (`mcp.ts:27-30`):* Lists exact high-leverage unknowns (dish identity, portion/leftovers, oil/butter, sauces/dressings, drink contents) and instructs: "Ask only what matters, and batch your questions in one message."
  - *Explicit photo non-storage rule (`mcp.ts:51`):* "Photos are only for your analysis; never try to store or upload them."
  - *Auto-returning daily/weekly progress on write (`mcp.ts:241`):* `log_meal` immediately appends computed daily + weekly remaining budget so no second tool call is needed.
  - *Anti-pattern identified (`mcp.ts:313`):* `update_meal` requires replacing the entire `items` array ("'items' replaces the whole item list, so include every item"), creating a drop-item hazard compared to `macro-mcp`'s `edit_item`.

### 4. `IrinaSer/Meal-AI-template` (pushed 2026-07-22)
- **URL:** https://github.com/IrinaSer/Meal-AI-template (`CLAUDE.md`, `scripts/jsonl-edit.py`, `.claude/skills/*`, `.claude/settings.json`)
- **Storage & Interface:** Zero-server Claude Code workspace: `data/diary.jsonl` + `reference/foods.csv` + Python CLI helper (`scripts/jsonl-edit.py`) + 10 modular skills + `jq`/Python deterministic renderers + `launchd` `claude -p` weekly digest.
- **Key verified patterns & gaps in code:**
  - *Why they built a JSONL CLI helper (`jsonl-edit.py:4-10`):* Explicitly documents that manual LLM edits concatenated lines, dropped trailing `\n`, and wrote invalid JSON; helper adds `fcntl.flock`, atomic `tmp + os.replace`, JSON validation, automatic `total` summation from `items`, and ambiguous-key refusal listing `line:N` candidates (`jsonl-edit.py:114-116`).
  - *Zero-API deterministic view rendering (`CLAUDE.md:80-90`):* `render-diary.sh` (`jq`) and `render-trends.py` render readable Markdown summaries and Unicode sparklines without spending LLM tokens.
  - *30-day photo TTL (`CLAUDE.md:18`, `log-meal/SKILL.md:38-40`):* Inline chat photos set `"photo": null`; inbox photos are pruned after 30 days by `cleanup-photos`.
  - *Duplicate-log debounce (`log-meal/SKILL.md:71-75`):* Checks if last entry was <2 minutes ago with matching items before re-logging.
  - *Three concrete gaps to avoid:* (a) `.claude/settings.json` still allows `Edit(data/**)` / `Write(data/**)` rather than enforcing CLI-only writes via deny/hook; (b) LLM still scales per-100g values mentally before calling `jsonl-edit.py`; (c) `save()` lacks `fsync(file)` and `fsync(dir)`.

### 5. `worthingtonjg/cron-skill` (pushed 2026-05-13)
- **URL:** https://github.com/worthingtonjg/cron-skill (`scripts/nutrition.py`, `AGENTS.md`)
- **Storage & Interface:** Zero-dependency Python CLI over `data/foods.yml`, `data/nutrients.yml`, and daily Markdown tables (`diary_YYYY_MM_DD.md`) with blood-sugar + electrolyte/macro tracking.
- **Key pitfall in code:** `build_totals()` (`nutrition.py:360-372`) recomputes historical days live from `data/foods.yml` rather than snapshotting nutrients on each entry, so editing a food's nutrition silently rewrites past days; also lacks file locking, atomic rename, and `--json` output.
