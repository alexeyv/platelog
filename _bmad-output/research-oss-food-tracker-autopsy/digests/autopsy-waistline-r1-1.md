# Digest: Deep Autopsy — `davidhealey/waistline`

- **Repository:** https://github.com/davidhealey/waistline
- **Accessed:** 2026-12-01
- **Metrics:** 762 stars, 96 forks, 3,406 commits (2018-04-27 to 2026-10-21), 180 open / 505 closed issues, 306 closed PRs.
- **Stack / Storage:** JavaScript (Cordova/Framework7) + browser IndexedDB (`www/assets/js/db-handler.js`, database version 34).
- **High-churn core files:** `diary.js` (226 commits), `food-editor.js` (152), `settings.js` (145), `statistics.js` (136), `foods-meals-recipes.js` (131), `foodlist.js`/`food-list.js` (209 combined), `goals.js` (83), `open-food-facts.js` (82), `meals.js` (66), `recipe-editor.js` (58).

## 1. Schema Evolution & Migration Scar Tissue (`www/assets/js/db-handler.js`)
- **34 IndexedDB schema versions** (`databaseVersion = 34`), with heavy imperative cursor-rewrite data migrations in `upgradeDatabase()`:
  - **v30 monolithic rewrite:** Combined `portion` string (`"100g"`) had to be regex-split into numeric `portion` + `unit` across 4 object stores (`diary`, `foodList`, `meals`, `recipes`); nutriment keys renamed (`carbs`→`carbohydrates`, `protein`→`proteins`, `sugar`→`sugars`); separate `log` (body weight) store merged into `diary`; Quick Add calories retrofitted as a synthetic food item.
  - **v31 UTC-midnight migration:** Rewrote all `diary.dateTime` values to `Date.UTC(year, month, day)` trying to cure multi-year date-drift bugs (#52, 58 comments).
  - **v34 barcode leading-zero migration** (commit `6fe183368aa18801c22a383449679544f921e880`, 2024-11-24; issue #867, 23 comments): UPC-A (12-digit) vs EAN-13 (13-digit with leading `0`) mismatch prevented barcode scans from matching locally corrected foods. Had to strip leading zeros and add `originalBarcode` across `foodList` via cursor migration.
  - **Lost goals during settings schema migration** (commit `d6dd465174892c56f6ed5236bf7f3df04a8384bc`, 2022-03-27): `migrateSettings` checked `nutriments.includes(key)` and forgot `app.measurements.includes(key)`, silently dropping user measurement goals on upgrade.

## 2. Live-Reference Diary Architecture & Soft-Delete Cascade
- **Diary stores references (`{id, type, portion, quantity}`), NOT nutrient snapshots** (`www/activities/diary/js/diary.js` lines 242–246; `www/activities/foods-meals-recipes/js/foods-meals-recipes.js` `getItem()`). Every diary view/export dynamically re-fetches the food/recipe record and recalculates macros.
- **Consequence 1 — Forced soft-delete (`archived: true`) complexity:** Deleting a food would orphan past diary rows, forcing an `archived` flag, custom `getFirstNonArchived` lookup, and a cascade of bugs: `cdcc3feb` (2021-03-08, archived items breaking foodlist), `49171a6a` (2021-08-07, rescanning archived barcode), `3282ee8d` (2022-06-18, scanning archived items), PR #593 (2022-06-21, adding Archived filter + restore UI).
- **Consequence 2 — Retroactive history mutation & food-editor linking trap:** Editing a food's nutrition mutates past diary days; issue #461 (open, 21 comments, 2022-01-23) and #691 (open, 17 comments, 2023-02-16) document user pain with the "link" (chain) auto-scaling toggle in `food-editor.js` corrupting values when switching between `g` and `piece`.

## 3. Eight-Year Calendar-Date vs UTC-Timestamp War
- Issue #52 (`Dates keep reseting and changing`, 2018-09-04, 58 comments): maintainer lamented "Javascript dates are horrible!" as diary entries shifted to yesterday.
- Issue #698 (`"Invalid date" shown after added all entries`, 2023-02-19, +6 reactions, 7 comments): v3.6.0 regression rendered "Invalid date" on all entries.
- Even 5+ years AFTER v31 standardized on UTC-midnight JS `Date` objects, **three separate 2026 bug fixes** were required because mixing JS `Date` UTC storage with local-time getters (`getFullYear`/`getDate`/`setHours`) shifts every date west of Greenwich backward by one day:
  - `ba36e35030e114ec67ea5905d52306e62d88e4e5` (2026-08-21, fixes #979): *"Fix Statistics date range using local getters on UTC dates"*
  - `8e4838f98cf97f4dae82f33a8e33cca51b1af2fa` (2026-09-08): *"Fix diary chart querying in local time while diary data is stored in UTC-midnight and statistics queries in UTC time."*
  - `6a7258b428f5ec77dcc0bc255cbf0d8ffdc5b69f` (2026-10-21, PR #983): statistics date-range off-by-one.

## 4. Recipe Math, Reverted UX & Unit/Nutrient Pitfalls
- **Reverted recipe-serving design:** Commit `23baece5e53be58572569e482f46addd6d41a217` (2022-10-08, PR #645) hid the "number of servings" field for recipes; **3 months later**, commit `3bf609ecb6fc1b00517367dd31950ac7a445b0d6` (2023-01-07, PR #664) had to add it back.
- **Unresolved recipe yield friction:** Issue #806 (open, 9 comments, 2024-04-18) — users forced to manually sum ingredient weights/servings to compute a recipe's total amount.
- **Zero-calorie falsy bug:** Issue #33 (2018-08-05) — form validation treated `0` calories as missing/falsy ("Please complete all required fields"), blocking water/tea/diet drinks.
- **Negative energy & percentage goals:** Issue #596 (2022-07-01, 21 comments) + commit `b6a5ecbfe85eb806c204469e8a475f2fd0ce2ce8` (2022-07-02) — logging negative calories (exercise) broke percentage-of-energy macro goals.
- **kJ vs kcal confusion:** Issue #44 (2018-08-26, OFF imported kJ instead of kcal) and commit `331e8e7fdb6252b7872f8c851298756bbe56d0fa` (2023-10-03, fallback to kJ when kcal empty).
- **Float/rounding regressions:** Commit `f010d1a59ecd60b2bb238c350034832a4130a5bc` (2024-09-15, rounding of stored stats in non-standard units) and `930d6eb25dc56ccff4b7dfaa3fa21fbd9e70f4ae` (2025-04-07, adding `+`/`-` expression support in portion size broke float entry).

## 5. External Food Database Breakage (Open Food Facts & USDA FDC)
- **USDA vs EU Carb-Definition Collision:** Commit `16196a3d10e284d42c54bb39b6a4ecb108005d39` (2022-09-10, PR #622) had to subtract `fiber` from USDA `carbohydrates` because USDA reports *total* carbs while EU/OFF reports *available* carbs (and even introduced a JS precedence bug `correctedCarbs < result.nutrition.sugars || 0`).
- **USDA Display-Name Fragility:** Commit `6a6bc4fbf8f29f23201214d9582f8b6960204bda` (2023-01-07, PR #661) broke on exact `nutrientName == "Energy"` (USDA Foundation uses `"Energy (Atwater General Factors)"`); commit `c475749f8b583aaea938ff2d8be8f24331c6c51e` (2024-11-24, PR #874) broke when USDA sugar name changed from `"Sugars, total including NLEA"` to `"Total Sugars"`.
- **USDA Error-Code Misclassification:** Commit `dfb8a6e9e8a36f3a107e4ea09ad14d1e4494428f` (2026-07-04, PR #960) — boolean `testApiKey()` reported HTTP 429 (`OVER_RATE_LIMIT`) and 5xx outages as `"API Key Invalid"`.
- **Open Food Facts Dirty Data & Unreliability:**
  - `0130a249` (2022-04-21): useless/non-numeric `serving_size` strings crashed/corrupted imports.
  - `c87c4d55` (2022-04-22) & `cc5e6656` (2022-04-23): repeated regex patches trying to detect liquid units (`ml|cl|l`) from free-text `serving_size`.
  - `79fb929a` (2026-02-23, PR #940): items missing the `nutriments` object entirely crashed parser.
  - `f77d2000` (2025-06-01, PR #911) + Issue #956 (open, 32 comments, 2026-05-30) + Issue #509: OFF Search API v2 routinely times out past 30s, leaving search dead.
  - Issue #526 (open, 11 comments, 2022-03-21) & #972 (2026-08-02): searching generic whole foods returns a deluge of branded OFF items; users demand source badges and per-DB filtering.

## 6. Backup, Export & Security Bugs
- **Credential Leak in JSON Backup:** Commit `9ae6c16dbbc83e0326ed536ea9b2c377157d5a8e` (2026-08-31, PR #987) — full JSON backup dumped `localStorage` verbatim, exporting plaintext `off-password`, `usda-key`, and `icu-key`.
- **Silent Single-Day CSV Export Bug:** Commit `e6fce6e06a6732d81f7d38e870f8843f4630b735` (2026-08-27, PR #985) — `getDataFromDb(new Date(), undefined)` instead of `new Date(0)` silently exported only today's diary rows.
- **Reverted Backup Directory Change:** Commit `71463816c78c335675b8cd5456dcf1ed9aba369f` (2021-06-05) reverted custom backup directory handling after breaking Android backups.
