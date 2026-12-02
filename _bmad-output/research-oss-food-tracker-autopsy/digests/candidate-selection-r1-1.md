# Digest: Dimension 1 — OSS Food Tracker Candidate Selection & Landscape (Round 1)

Accessed: 2026-12-01
Method: GitHub REST/Search API (`gh api`, `gh search repos`) + curated list `jrhizor/awesome-nutrition-tracking` inspection.

## Candidate Matrix (Verified via GitHub API on 2026-12-01)

| Repository | Created | Last Pushed | Stars | Forks | Commits | Open Issues | Closed Issues | Closed PRs | Primary Stack / Storage | Nutrition Depth & Verdict |
|---|---|---|---|---|---|---|---|---|---|---|
| `wger-project/wger` | 2013-01-19 | 2026-11-30 | 7,348 | 1,090 | 9,878 | 233 | 805 | 1,480 | Python / Django / PostgreSQL (SQLite) | **SELECTED.** Longest-lived OSS nutrition+fitness repo (13.9 yrs), 39 Django migrations in `wger/nutrition/migrations/`, OFF/USDA sync, weight units, meal plans & diary logs. |
| `davidhealey/waistline` | 2018-05-04 | 2026-10-21 | 762 | 96 | 3,406 | 180 | 505 | 306 | JavaScript / Cordova / IndexedDB (Dexie) | **SELECTED.** Longest-lived pure calorie/nutrition tracker (8.6 yrs), local-first IndexedDB migrations, recipes/meals/foods/goals, OFF+USDA, JSON/CSV backup/import. |
| `simonoppowa/OpenNutriTracker` | 2022-09-21 | 2026-12-01 | 3,102 | 437 | 1,764 | 279 | 570 | 800 | Dart / Flutter / Hive NoSQL | **SELECTED.** Highest-starred pure mobile calorie tracker (4.2 yrs), binary NoSQL TypeAdapter schema evolution, OFF+FDC, recipes, custom meals, units, recent AI meal logging (#648). |
| `CodeWithCJ/SparkyFitness` | 2025-06-21 | 2026-12-02 | 6,915 | 497 | 9,663 | 207 | 1,355 | 2,245 | TypeScript / React / PostgreSQL (328 SQL migrations, 105 nutrition) | **PASSED OVER (Runner-up / Secondary reference).** Huge star count & rapid AI-assisted velocity, but only 17 months old and broad surface area (workouts, family challenges, OIDC, Fitbit/Hevy). Selected repos cover 4.2–13.9 yrs of longitudinal upgrade survival across 3 distinct storage engines. |
| `maksimowiczm/FoodYou` | 2025-01-14 | 2026-11-01 | 638 | 70 | 1,025 | 101 | — | — | Kotlin / Android / Room SQLite | **PASSED OVER.** Pure nutrition tracker, but <2 yrs old; Waistline and OpenNutriTracker offer deeper multi-year issue & migration histories. |
| `TraceApps/nutritrace` | 2026-04-09 | 2026-12-01 | 423 | 61 | 108 | 25 | — | — | JavaScript / Docker | **PASSED OVER.** Only 8 months old and 108 commits — insufficient longitudinal migration scar tissue. |
| `brandonp2412/FitBook` | 2024-05-14 | 2026-12-02 | 185 | 26 | 1,448 | 0 | — | — | Dart / Flutter / Drift SQLite | **PASSED OVER.** Lower adoption/issue discussion volume than OpenNutriTracker (185 vs 3,102 stars; 0 open issues). |
| `dylanleigh/PriceAndNutritionTrackingSystem` (PANTS) | 2019-01-21 | 2025-09-27 | 134 | 26 | 317 | 4 | — | — | Python | **PASSED OVER.** Small contributor/issue footprint (317 commits, 4 open issues); stalled since Sep 2025. |
| `LowCarbCheck/openplate` | 2026-08-19 | 2026-12-01 | 74 | 3 | 1,251 | 2 | 1 | 24 | TypeScript / PWA | **PASSED OVER.** Only 3.5 months old, 3 total issues — zero multi-year scar tissue. |
| `johnste/eats` | 2026-11-24 | 2026-11-26 | 1 | 0 | — | 0 | 0 | 0 | TypeScript / Postgres / MCP | **PASSED OVER.** Brand-new personal project (1 week old, 1 star, 0 issues). |
| `frictionlesscode/macro-mcp` | 2026-08-14 | 2026-10-27 | 0 | 0 | — | 1 | — | — | Python / SQLite / MCP | **PASSED OVER.** Personal project (0 stars, 3.5 months old, 1 issue). |
| `LogMeals` | — | — | ≤3 | — | — | — | — | — | Commercial API / student demos | **PASSED OVER.** Commercial LogMeal API with only tiny student/demo wrappers (≤3 stars) on GitHub. |

## Selection Rationale
The selected triad — **`wger-project/wger`**, **`davidhealey/waistline`**, and **`simonoppowa/OpenNutriTracker`** — maximizes longitudinal scar tissue (4.2 to 13.9 years of real users surviving upgrades), pure nutrition-domain depth (foods, recipes, units, diary logs, goals, OFF/USDA integration), and storage-engine diversity (relational PostgreSQL/Django migrations, client-side IndexedDB/Dexie upgrades, and typed binary Hive NoSQL boxes).

## Leads Worth Checking
- Note from SparkyFitness ecosystem: community repo `petermcneil/openfoodfacts-serving` ("Self-hosted Open Food Facts API shim — serves the search and barcode endpoints SparkyFitness calls from a country-filtered DuckDB extract of the OFF Parquet export") and SparkyFitness issue #675 ("Custom nutrients cause all charts of historic data to disappear") — useful as secondary cross-check evidence on OFF API pain and custom nutrient schema pitfalls.
