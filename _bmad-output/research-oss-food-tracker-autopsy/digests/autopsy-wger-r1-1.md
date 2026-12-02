# Digest: Deep Autopsy — `wger-project/wger`

- **Repository:** https://github.com/wger-project/wger
- **Accessed:** 2026-12-01
- **Metrics:** 7,348 stars, 1,090 forks, 9,878 commits (2012-07-30 to 2026-11-27), 233 open / 805 closed issues, 1,480 closed PRs.
- **Stack / Storage:** Python / Django + PostgreSQL (SQLite dev) + PowerSync offline sync, 38 numbered Django migrations in `wger/nutrition/migrations/` (`0001_initial.py` through `0038_alter_logitem_options.py`).
- **High-churn nutrition files:** `models.py` (131 commits before package split), `api/views.py` (112), `views/ingredient.py` (91), `views/plan.py` (85), `models/ingredient.py` (80), `sync.py` (66), `import-off-products.py` (33), `views/unit.py` (31), `views/unit_ingredient.py` (30).

## 1. Fourteen Years of Relational Schema Migration Scar Tissue (`wger/nutrition/migrations/`)
- **Three-Phase Weight Unit Collapse (`0031_start_weight_unit_merge.py` → `0032_continue_weight_unit_merge.py` → `0033_finalize_weight_unit_merge.py`, split across 3 transactions in `ebf67c903d9d8e64491a30c26dca5a201876b2fb`, 2026-04-13; simplified in `1f6c32549cf2d5d3cb9f4f90f1b5f78fb71f37b7`, 2026-04-03):**
  - For over a decade, wger normalized serving units into two tables: a global `WeightUnit` catalog (`slice`, `cup`, etc.) plus `IngredientWeightUnit(ingredient, unit, amount, gram)`. That forced extra joins, caused duplicate OFF serving units (`bcfdde1a966d8cea870be88c5a0571219c2182c0`, 2026-04-20), and broke sync. Merging them into a single per-ingredient `IngredientWeightUnit(ingredient, name, gram, uuid)` required three separate transactional migrations and deleting all unreferenced legacy USDA units.
- **Late Retrofit of UUIDv7 Primary Keys (`0035_add_uuids.py`, commit `ea55901258646749ea61a8c4d97385deeb1aaef5`, 2026-05-02):**
  - After 13+ years of integer auto-increment PKs, adding offline-first mobile sync forced a complex 3-phase migration across `NutritionPlan`, `Meal`, `MealItem`, and `LogItem`: add `uuid` -> backfill -> add temporary `_tmp` FK columns in strict parent-first order -> drop integer PK and promote `uuid` to `id`.
- **3-Million-Row Food Catalog Sync WAL Explosion (`0037_powersync_synced_ingredient_tables.py`):**
  - Syncing the ~3M-row `nutrition_ingredient` table directly through PowerSync created ~3M buckets and bloated PostgreSQL WAL by **~25 GB** during initial snapshot replication. Required creating a trigger-maintained shadow table (`nutrition_synced_ingredient`) that mirrors ONLY ingredients referenced by actual logs/meals — creating a permanent lockstep maintenance hazard because Postgres >= 11 metadata-only `ADD COLUMN ... DEFAULT` does NOT fire `AFTER UPDATE` triggers!
- **Unused Search Index Mistake (`0020_full_text_search.py` → `0034_ingredient_trigram_gin_index.py`):**
  - `0020` created a `btree_gin` GIN index on `ingredient.name` (`nutrition_i_search__f274b7_gin`) that **could not accelerate `SIMILARITY()` / `TrigramSimilarity` queries** at all! Had to drop it in `0034` and replace it with `gin_trgm_ops`.
- **Dated Goal Windows Retrofitted 12 Years Late (`0026_add_start_and_end_fields.py` & `0027_prefill_end_date.py`, Sep 2025):**
  - `NutritionPlan` originally had only `creation_date` with no `start`/`end` bounds, making historical goal comparison ambiguous until two migrations added `start`/`end` and backfilled each plan's `end` from the next plan's `start`.
- **`auto_now=True` Timestamp Bug on `LogItem` (`0005_logitem.py` → `0011_alter_logitem_datetime.py`, 2022-05-16):**
  - `LogItem.datetime` launched with Django's `auto_now=True`, silently overwriting a diary entry's date to *now* whenever edited; had to migrate to `default=timezone.now`.
- **Reverted Migrations:** `88af124197d96b1aa1f63b4ff81ae26aa8f63994` (2024-05-23, reverted consolidating fiber spelling migrations `0021`/`0023` because deployed instances had already applied `0021`), `aec124643190e2d2e5e8450b7a154d79ade9b8c6` (2024-09-19, reverted adding FK to user table).

## 2. Live-Join Diary, CASCADE Hazards, & Missing-vs-Zero Collapse
- **No Nutrient Snapshots + Destructive Cascades (`wger/nutrition/models/log.py`, `wger/nutrition/helpers.py`):**
  - `LogItem` holds live FKs to `Ingredient` (`on_delete=models.CASCADE`), `IngredientWeightUnit` (`on_delete=models.CASCADE`), and `NutritionPlan` (`on_delete=models.CASCADE`), computing macros dynamically on read via `BaseMealItem.get_nutritional_values()`.
  - Consequences: (a) any OFF delta sync or ingredient edit retroactively alters historical diary totals; (b) deleting a plan, ingredient, or weight unit cascades and wipes past diary logs (making `#1676 Handle deleted products` dangerous); (c) users cannot log food without first creating a `NutritionPlan` (Issue `#575`, open since 2020-12-09!).
- **Zero Collapsing to `None` (`wger/nutrition/helpers.py` lines 65–75):**
  - `if self.ingredient.fiber:` (and `carbohydrates_sugar`, `fat_saturated`, `sodium`) uses truthiness instead of `is not None`, collapsing legitimate `0.00 g` values into `None` (missing/unknown)!
- **Arbitrary Amount Bounds (`wger/nutrition/models/log.py` lines 110–116):**
  - `amount` has `MinValueValidator(Decimal(1)), MaxValueValidator(Decimal(1000))` — rejecting fractional counts (`0.5` unit) and >1000 g/mL single entries.
- **Nondeterministic Pagination on Same-Timestamp Meal Logs (`8f145e53ccbd70e6336975f667999917cb14b4fd`, 2026-11-07, closes #2588):**
  - Logging a whole meal gave every `LogItem` the identical `datetime`, causing PostgreSQL paginated API queries (`/api/v2/nutritiondiary/`) to duplicate and skip rows until `-id` was added to `Meta.ordering`.

## 3. External Food-Database Ingestion & Validation Scar Tissue
- **Macro Sum > 100 g Rejection Bug (`cd6c676028b899e9f0faa7deb7e4ee97f89248dd`, 2026-07-28, fixes #2440):**
  - Strict validation `carbohydrates + protein + fat > 100` silently dropped real Open Food Facts products (e.g., Slovenian pistachio spread, barcode `3830061698734`) because **EU Regulation 1169/2011** rounding tolerances allow legal nutrition labels to sum slightly above 100 g per 100 g. Raised cap to `105` to match OFF's `nutrition-value-total-over-105` check.
- **Negative & `NaN` Nutrient Ingestion (`a5cb14be4b723ae9c4eed432cb3404d00dd48ed1`, 2026-10-30, refs #2564):**
  - `IngredientData.sanity_checks()` previously accepted negative nutrients and `NaN` (crashing with `decimal.InvalidOperation` instead of `ValueError` and aborting bulk imports). Fixed to reject negative/non-finite values while preserving explicit `0` and `None`, and continuing bulk imports past bad records.
- **OFF Schema Drift & Transport Quirks:**
  - `e0bda16a` (2026-05-17): products lacking top-level `product_name` (having only `product_name_en`/`product_name_de`) were dropped until fallback logic was added.
  - `49082b79` (2026-10-24): OFF delta index fetch broke/throttled without a proper `User-Agent` header.
  - `9599fbd1` (2026-04-16, #1676): OFF delta feeds never emit tombstones for deleted/merged products, requiring a separate reconciliation command.
  - `d15a5a64` (2026-05-25, #2356) & `8483c7c5` (2026-05-25, #2355): unknown language code defaulted to English, and live barcode fetch result was fetched and never returned to the caller!

## 4. Unit Conversion & Search Ranking Scar Tissue
- **Imperial Body-Weight Unit Corrupting Macro Percentages (`8a026b8bfb935a64b5f04ebe5fd69600f799739e`, 2026-08-10):**
  - Macro percentage formulas indexed `ENERGY_FACTOR['carbohydrates'][unit]` with the user's body-weight preference (`lb` vs `kg`) instead of `'kg'`, breaking calorie-% splits for every imperial-unit user.
- **Multi-Year Food Search Ranking Journey (#652, #2340, `b7c6a077`, `9ba3694c`, `26f80bd8`, `15fbcc24`, `2ad8784d`, `80c818e9`):**
  - Searching a 3M-row OFF/USDA catalog required: trigram GIN index (`0034`), bounding short queries (`26f80bd8`), preserving typo matches (`9ba3694c`), stable ordering tie-breakers (`2ad8784d`), and finally **opt-in personal-history ingredient search ranking** (`80c818e9df14f61926be94e8a14b60cd2bf4fb5f`, 2026-11-24) — confirming that boosting the user's own recently/frequently logged foods is indispensable over raw global catalog search.
- **Persistent User Pain Points:** Lack of first-class Recipes (Issue `#799`, open since 2021-09-04), friction requiring a Nutrition Plan just to log calories (`#575`, open since 2020-12-09), sticky cleared goals (`#1641`, 2024-04-21), and ingredient search relevance (`#2340`, open 2026-05-14).
