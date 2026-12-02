---
title: 'Technical research: Prior Art, Domain Models, API Shapes & Food Databases for Food Tracking'
type: 'technical'
topic: 'Prior Art, Domain Models, API Shapes & Food Databases for Food Tracking'
decision: "Design Platelog's core domain model, entity schemas, units/conversions, provenance semantics, and CLI/API shape grounded in mature commercial trackers, platform health APIs, open-source trackers, and national food composition databases."
source: 'native-run'
status: complete
preset: 'deep'
validation: 'normal'
created: '2026-12-01'
updated: '2026-12-01'
claims_verified: 23
claims_unverified: 1
claims_overturned: 0
---

# Technical research: Prior Art, Domain Models, API Shapes & Food Databases for Food Tracking

**Decision this research serves:** Design Platelog's core domain model, entity schemas, units/conversions, provenance semantics, and CLI/API shape grounded in mature commercial trackers, platform health APIs, open-source trackers, and national food composition databases.

## Executive Summary

**Decision verdict:** Model Platelog around **per-100 g canonical foods with decoupled portion/density conversion tables**, **cooked-yield-aware versioned recipes that adapt into the same logging pipeline as foods**, **immutable log-entry snapshots updated via monotonic version replacement**, **separate amount-provenance and nutrient-provenance enums**, **explicit `NULL`-preserving nutrient math with coverage counts**, **INFOODS-typed carbohydrate semantics (`CHOCDF` vs. `CHOAVL`)**, and **effective-dated target schedules**. Compute daily and period totals dynamically from active log rows rather than persisting mutable running totals.

**Three highest-leverage findings driving this architecture:**

1. **Snapshot isolation and monotonic versioning are non-negotiable for long-term logs.** Commercial and open-source trackers split sharply between live-reference diaries (`wger` `LogItem` with `CASCADE` deletes [20], `Waistline` `flattenItem` [28], and `Cronometer`'s destructive "Update Old Entries" prompt [3]) and snapshot diaries (`MacroFactor` [7], `OpenNutriTracker` `IntakeEntity` [22]). Meanwhile, both mobile health standards converged independently on immutable records amended via monotonic version keys — Apple HealthKit `(HKMetadataKeySyncIdentifier, HKMetadataKeySyncVersion)` [15] and Android Health Connect `Metadata(clientRecordId, clientRecordVersion)` [17].
2. **Food composition databases carry silent semantic landmines that corrupt naive imports.** North American databases (`CNF` [32], `USDA FDC` [34]) report total carbohydrate by difference (`CHOCDF`, including fiber), whereas European open tables (`CIQUAL 2025` [39], `Livsmedelsverket` [40], `UK CoFID` [41], `German BLS 4.0` [42]) report available carbohydrate (`CHOAVL`, excluding fiber) [43][44]. Simultaneously, `USDA Foundation Foods` frequently omit legacy kcal ID `1008` in favor of Atwater IDs `2047`/`2048` [35][45], `CNF` expresses portion conversions as multipliers against 100 g rather than gram weights [31][32], and `Open Food Facts` emits polymorphic JSON types alongside frequent kJ/kcal reversals and salt-vs-sodium mismatches [38][46].
3. **Dual provenance (`amount_source` × `nutrient_source`) is an unaddressed industry gap.** None of the ten inspected trackers or health standards separates *how the eaten mass was determined* from *where the nutrient profile originated* [44]; commercial apps at best expose database origin [1] or a coarse recording-method flag [17]. Yet separating both dimensions alongside tri-state missingness (`measured` vs. `logical_zero`/`trace` vs. `NULL` unknown) [4][40][41] is what prevents daily sums from lying under clinical or long-term metabolic tracking.

**Biggest caveat:** Official open machine-readable national food composition databases now cover North America (`CNF`, `USDA FDC`) and Western/Northern Europe (`CIQUAL 2025`, `Livsmedelsverket`, `CoFID 2021`, `BLS 4.0` under CC BY 4.0 [42]), but **Russia and much of Eastern Europe still lack an official open machine-readable API** (unverified absence-of-evidence finding via FAO/INFOODS catalog [47]). Home-cooked non-US dishes therefore cannot rely on upstream databases; low-friction personal food lists and cooked-yield recipes are load-bearing.

---

## Dimension 1: Commercial Trackers, Nutrition APIs & Platform Health Standards

### Comparative Matrix

| System | Canonical Food Unit | Portion / Conversion Model | Recipes & Cooked Yield | Diary Grouping & Time Boundary | History Isolation & Amendments | Targets & Missing Nutrients | API / Export |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **Cronometer** [1][2][3][4][5] | Per-100 g lab DBs (NCCDB, USDA SR28, CNF, IFCDB) + label-only CRDB [1] | Gram weight + curated serving sizes per food [1][2] | Cooked Recipe Weight subtracts mass delta from water; conserves non-water nutrients [2] | Meal groups + diary date | Live-ref edit prompts "Update Old Entries" (no undo [3]); "Edit a Copy" or "Explode Recipe" workarounds [3] | Named Macro Scheduler templates (day-of-week + single-day override, retroactive edit risk [5]); hides sparse micros so blanks don't mislead [4] | Web CSV/JSON export; no public personal REST API |
| **MacroFactor** [6][7][8][9] | Curated DB + custom foods | Gram/oz + standard servings | Custom recipes with Total Weight (cooked yield) + explode in log | Interactive **timeline** (timestamped items, no forced meal buckets [6]) | **Strict snapshot isolation**: editing a food/recipe never mutates history; re-log to update [7] | Coached/manual targets with calorie floors, macro limits, and day-of-week calorie shifting [8] | Granular & Quick spreadsheet export [9]; no public REST API |
| **FatSecret Platform API** [10][11][12] | Serving-bound (`serving_id`), not canonical 100 g [10] | `metric_serving_amount` + `metric_serving_unit` (`g`/`ml`/`oz`); v5 appends synthetic `serving_id=0` 100 g rows that **cannot be logged** [10] | Parallel recipe endpoints (`number_of_servings`) | Logical `date` (epoch-day integer [12]) + fixed `meal` bucket (`food_entry.create` [11]) | Mutable diary entries (`food_entry.edit`/`delete`) | Localization requires `region` before `language` is honored [10][12] | Public REST/OAuth API (Premier tiers gated) |
| **Nutritionix API v2** [13] | Per-serving (`serving_qty`, `serving_unit`, `serving_weight_grams`) [13] | `alt_measures` array (`qty`, `measure`, `serving_weight` in g) [13] | `num_servings` divisor + optional `include_subrecipe` expansion [13] | ISO 8601 `consumed_at` + `timezone` [13] | Stateless NLP/lookup API (not a diary store) | Core `nf_*` macros + extensible `full_nutrients[{attr_id, value}]` keyed by USDA `attr_id` [13] | Commercial REST API (`x-app-id` / `x-app-key`) |
| **Apple HealthKit** [14][15] | No food catalog; absolute consumed quantities | None (pre-computed mass/energy units only) | None | `HKCorrelationTypeIdentifier.food` wrapping `HKQuantitySample`s + `HKMetadataKeyFoodType` [14] | **Immutable** samples; atomic replacement via `(HKMetadataKeySyncIdentifier, HKMetadataKeySyncVersion)` [15] | Missing nutrients omitted (absent sample vs. 0 sample) | On-device Swift/ObjC SDK |
| **Android Health Connect** [16][17] | No food catalog; absolute consumed quantities | None (pre-computed `Energy`/`Mass` only) | None | Interval (`startTime`, `endTime`, `startZoneOffset`, `endZoneOffset`) + `mealType` enum + `name` [16] | Versioned upsert via `Metadata(clientRecordId, clientRecordVersion)` [17] | **All 40+ nutrient fields nullable** (`Energy?`, `Mass?`); `recordingMethod` enum (`MANUAL_ENTRY`, etc.) [16][17] | On-device Jetpack SDK (`1.1.0`) |

### Key Design Lessons from Commercial & Platform Systems

- **Decouple canonical nutrition from serving definitions.** FatSecret's `food.get.v5` changelog exposes the long-term pain of serving-ID-bound schemas: because branded foods originally stored only package servings, FatSecret had to synthesize `100 g` / `100 ml` / `1 oz` servings with `serving_id = 0` that explicitly cannot be submitted to `food_entry.create` [10]. Storing canonical nutrients per 100 g (and treating servings as a separate lookup table to grams, like Nutritionix's `alt_measures` [13]) eliminates this failure mode completely.
- **Conservation-of-mass cooked recipe yield is the proven mathematical model.** Cronometer documents the exact physics of cooked-weight adjustment: weighing the finished pot and recording `cooked_weight_g` attributes the raw-minus-cooked mass delta to water evaporation (or absorption), leaving total energy, protein, carbohydrate, fat, fiber, and minerals unchanged and rescaling all per-100 g concentrations to the finished mass [2].
- **Timeline + optional meal labels beats rigid mandatory buckets.** MacroFactor's shift from Breakfast/Lunch/Dinner buckets to a time-stamped timeline removes friction for irregular schedules, grazing, and late-night snacks [6], while FatSecret's epoch-day integer `date` [12] and Health Connect's `startZoneOffset`/`endZoneOffset` [16] highlight that **wall-clock timestamp and logical eating day are distinct concepts** when a meal occurs at 01:30 AM or across time zones.
- **Platform health stores converged on immutable-record version replacement.** Both Apple HealthKit (`HKMetadataKeySyncIdentifier` + monotonically increasing `HKMetadataKeySyncVersion` [15]) and Android Health Connect (`Metadata.clientRecordId` + `clientRecordVersion` [17]) treat amendments as atomic replacement of an immutable record by logical identity + version rather than untracked in-place mutation. Health Connect further separates **nullable nutrient fields** (`null` = not measured/reported) from `0.0` [16], whereas Cronometer hides sparse micronutrients by default precisely because treating missing fields as zero misleads users about intake [4].
- **Hybrid fixed-core + extensible nutrient payloads scale cleanly.** Nutritionix API v2 puts high-frequency macros as typed top-level fields (`nf_calories`, `nf_protein`, etc.) while placing all 100+ secondary nutrients in a sparse `full_nutrients` list keyed by standard `attr_id` [13], avoiding both wide all-null columns and slow EAV queries for routine macro summaries.

---

## Dimension 2: Open-Source Trackers & The Six Hard Domain Seams

Direct source-code inspection of four established open-source repositories — **wger** (`wger-project/wger`), **OpenNutriTracker** (`simonoppowa/OpenNutriTracker`), **Waistline** (`davidhealey/waistline`), and **Tandoor Recipes** (`TandoorRecipes/recipes`) — exposes the exact implementation trade-offs that marketing pages conceal.

### Source-Verified Open-Source Schemas

- **wger (Django / PostgreSQL):** `Ingredient` normalizes core macros (`energy`, `protein`, `carbohydrates`, `fat`) to per-100 g with `[0, 100]` decimal validators, leaves `carbohydrates_sugar`, `fat_saturated`, `fiber`, and `sodium` nullable, stores provenance (`code`, `remote_id`, `source_name`, `source_url`, `language`), and indexes `name` with PostgreSQL `GinIndex(..., opclasses=['gin_trgm_ops'])` [18]. `IngredientWeightUnit` binds `(ingredient, name, gram: IntegerField)` — integer grams only [19]. Crucially, `LogItem` stores **live ForeignKeys** to `Ingredient` and `IngredientWeightUnit` with `on_delete=models.CASCADE` and **no nutrition snapshot**, meaning ingredient edits mutate history and deletes wipe diary rows [20]. Positively, `LogItem` uses `UUIDv7` primary keys (`ordering = ['-datetime', '-id']`) to break ties deterministically across concurrent meal entries [20], and `NutritionPlan` models effective-dated goals cleanly with `(start, end)` `DateField`s and nullable `goal_*` fields [21].
- **OpenNutriTracker (Flutter / Hive):** `IntakeEntity` embeds a full `MealEntity` snapshot (with all-nullable `double?` per-100 g fields in `MealNutrimentsEntity` [24]) directly inside each logged `IntakeDBO` [22], achieving MacroFactor-grade historical isolation. However, its getters coerce nulls to zero (`amount * (meal.nutriments.energyPerUnit ?? 0)`) during summation [22]. Two standout patterns from its codebase: (1) `RecipeEntity.toMealEntity()` adapts a recipe (`totalWeightG`, `aggregatedNutrimentsPer100`, `servingsCount`) into a standard `MealEntity` tagged `MealSourceEntity.recipe`, eliminating downstream special-casing [25]; and (2) `MealPortionEntity` carries `(label, localized, englishLabel)` because LLMs emit English portion names across locales (`#1157`) while users expect localized display labels (`#966`) [23]. Conversely, `TrackedDayEntity` documents real-world production bug `#1254`: persisting running daily totals on disk allows a single `NaN` nutriment to permanently poison a day's total until an explicit rebuild runs [26].
- **Waistline (Cordova / IndexedDB v34):** Maintains four stores — `foodList`, `diary` (one document per calendar day), `meals` (bundles that unpack into separate diary entries), and `recipes` (consolidated single-entry dishes) [27]. Contrary to surface appearances, `flattenItem()` in `foods-meals-recipes.js` strips logged diary items down to live references `{id, portion, quantity, type}` and re-fetches nutrition dynamically on render via `getItem()`, storing inline nutrition only for quick-adds [28].
- **Tandoor Recipes (Django / PostgreSQL):** Provides the most mature unit-conversion and recipe-composition model in open-source food software [29]. `UnitConversion(base_amount, base_unit, converted_amount, converted_unit, food=NULLABLE)` unifies global conversions (`food=NULL`, e.g., `1 kg = 1000 g`, `1 tbsp = 15 mL`) with food-specific density and count conversions (`food=<Food>`, e.g., `1 cup flour = 120 g`) [29]. `Food` supports hierarchical inheritance (`TreeModel`), `plural_name`, `fdc_id`, and `recipe` FK (a food produced by a recipe), while `Step.step_recipe` enables first-class **nested recipes** (e.g., homemade sauce inside a main dish) [29]. Tandoor's evolution from legacy `NutritionInformation` (macros defaulting to `0`) to extensible `PropertyType(fdc_id, unit)` + `Property(property_amount=NULLABLE)` proves the value of nullable properties, and `Automation(FOOD_ALIAS, UNIT_ALIAS)` plus PostgreSQL `trigram_threshold` handles alias normalization [29].

### Synthesis Across the Six Hard Domain Seams

| Domain Seam | What Works in Practice | What Breaks in Practice |
| :--- | :--- | :--- |
| **1. Foods & Servings/Portions** | Canonical **per-100 g** base (`wger` [18], `OpenNutriTracker` [24]) + decimal `gram_weight` portion table (`USDA` [34], `Nutritionix alt_measures` [13]) + `UnitConversion` with nullable `food_id` for global vs. food-specific volume/density (`Tandoor` [29]). | Serving-ID-bound foods (`FatSecret` unloggable `serving_id=0` [10]); integer-only gram units (`wger` [19]); assuming `1 mL == 1 g` without food density. |
| **2. Recipes & Composite Dishes** | Raw ingredient list + optional `cooked_yield_g` (water-delta conservation [2]); adapter exposing recipes as per-100 g foods (`OpenNutriTracker` [25]); recursive `sub_recipe_id` with DAG cycle check (`Tandoor` [29]); immutable versions or snapshots [7]. | Storing only serving count without cooked yield weight (breaks kitchen-scale scooping); live-reference recipe edits rewriting past logs (`Cronometer` [3], `wger` [20]). |
| **3. Meal Log Entries & Time Boundaries** | Flat item rows with optional `meal_label` / `meal_group_id` (`MacroFactor` timeline [6], `wger` `LogItem` [20]); both `eaten_at` (ISO 8601 + zone offset [16]) and explicit `eating_date` logical day [12]; full log-time snapshot [7][22]; monotonic `(entry_group_id, version)` or `supersedes_id` amendments [15][17]. | Mandatory rigid meal buckets (`FatSecret` [11]); live FKs with `CASCADE` delete (`wger` [20]); conflating UTC timestamp with local eating day at 01:30 AM; persisting mutable running daily totals (`OpenNutriTracker` `#1254` [26]). |
| **4. Dated Targets & Goals** | Append-only effective-dated `(effective_from, effective_to, day_type)` schedules (`wger` `NutritionPlan` [21], `MacroFactor` day-of-week shifting [8]); nullable `(min, target, max)` bounds so unset targets remain `NULL` [21][26]. | Editing a reusable target template in place and retroactively rewriting past days (`Cronometer` Macro Scheduler [5]); defaulting unconfigured nutrients to arbitrary medical limits or `0`. |
| **5. Provenance & Uncertainty (`NULL` vs `0`)** | Nullable nutrient columns (`Health Connect` [16], `Tandoor Property` [29]); explicit value-type flags (`measured`, `logical_zero`, `trace`, `imputed` per `Livsmedelsverket`/`EuroFIR` [40] and `CoFID` `N`/`Tr`/`0` [41]); reporting coverage counts alongside daily sums. | Coercing `NULL` to `0` silently during summation (`OpenNutriTracker` [22], `Cronometer` branded CRDB entries [4]); collapsing amount source and nutrient source into a single enum [44]. |
| **6. Multilingual Naming & Aliases** | Separate `food_aliases(food_id, alias, lang, script)` + `english_label` matching key on portions (`OpenNutriTracker` `#1157` [23], `Tandoor` `FOOD_ALIAS` [29]); script-agnostic trigram indexing (`SQLite FTS5 tokenize="trigram"` [30] or PostgreSQL `gin_trgm_ops` [18]). | Duplicating the same food per language (splits personal food history); relying on English stemmers (`unicode61` without substring matching) for inflected or non-Latin queries; ignoring FTS5 trigram's `<3`-character query limitation [30]. |

---

## Dimension 3: National & Crowd-Sourced Food Composition Databases

### 1. Canadian Nutrient File (CNF — Health Canada)

- **Structure & Live API:** Free, no API key required, bilingual (`lang=en` / `lang=fr`), JSON/XML endpoints under `https://food-nutrition.canada.ca/api/canadian-nutrient-file/` (`food`, `foodgroup`, `nutrientname`, `nutrientamount`, `nutrientgroup`, `nutrientsource`, `servingsize`, `refuseamount`, `yieldamount`) [31][32]. Relational CSV/Access bulk downloads mirror five core tables (`FOOD NAME`, `NUTRIENT AMOUNT`, `CONVERSION FACTOR`, `REFUSE AMOUNT`, `YIELD AMOUNT`) under the **Open Government Licence – Canada** [33].
- **Schema Quirks & Gotchas:**
  1. **No server-side search endpoint:** Clients must download the full `/food` catalog once (~5,690 foods) and match locally before fetching `/nutrientamount/?id=FOOD_CODE` [31].
  2. **Conversion factors are 100 g multipliers, not grams:** Live `/servingsize` returns `conversion_factor_value` as `portion_grams / 100` (e.g., `0.75` for `"1 food guide serving = 75g"` and `0.59175` for `"100ml chopped or diced"` roasted chicken breast) [32]. Treating this field as grams under-scales portions by 100×.
  3. **Divergent nutrient IDs vs. USDA codes, plus built-in INFOODS tagnames:** The live `/nutrientname` table contains 152 nutrients carrying `nutrient_name_id`, `nutrient_code` (legacy USDA SR number), `nutrient_symbol`, and INFOODS `tagname` (`ENERC_KCAL`, `PROCNT`, `FAT`, `CHOCDF`, `FIBTG`, `SUGAR`, `FASAT`, `NA`, `K`) [32]. Crucially, `nutrient_name_id` diverges from `nutrient_code` on several nutrients (e.g., Naturally Occurring Folate: `nutrient_name_id = 806` vs. `nutrient_code = 432`, `tagname = FOLFD`) [32].
  4. **Stale update cadence:** The latest full edition remains **CNF 2015** [33]; modern commercial foods, plant-based staples, and non-North American cooked dishes are absent.

### 2. USDA FoodData Central (FDC)

- **Four Structurally Distinct Data Types (Oct 2026 Manifest [34]):**

| FDC Data Type | Latest Release | CSV Size (Zip / Unzip) | JSON Size (Zip / Unzip) | Update Cadence | Primary Role & Caveats |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Foundation Foods** | 10/2026 [34] | 4.1 MB / 35 MB [34] | 681 KB / 9 MB [34] | Semi-annual (expanding) | Highest analytical curation; frequently omits legacy kcal `1008` in favor of Atwater `2047`/`2048` [35][45]. |
| **SR Legacy** | 04/2018 (frozen) [34] | 6.7 MB / 54 MB [34] | 12.3 MB / 205 MB [34] | **Frozen / deprecated** | Broad generic whole-food backbone; uses legacy kcal `1008` (`nutrient_nbr` `208`) [34][45]. |
| **FNDDS (Survey)** | 10/2024 (`2021–2023`) [34] | 200 MB / 1.6 GB [34] | 3.7 MB / 64 MB [34] | Biennial (NHANES) | As-consumed US mixed dishes and restaurant items with yield/retention adjustments [34]. |
| **Branded Foods** | 10/2026 [34] | 432 MB / 3.0 GB [34] | 187 MB / 3.0 GB [34] | Monthly/semi-annual | Manufacturer label submissions; NLEA rounding distortion + duplicate GTIN revisions [34][36]. |

- **Offline Bundling Verdict:** **Foundation Foods + SR Legacy combined is just ~10.8 MB zipped CSV (~89 MB unzipped)** [34], making a curated local SQLite bundle completely feasible for a "just a folder" CLI, whereas **Branded Foods is 3.0 GB unzipped** [34] and should remain on-demand (via the free `api.data.gov` REST API, capped at **1,000 requests/hour/IP** [35]) or an opt-in sidecar download.
- **Three Major FDC Schema Traps:**
  1. **Dual nutrient keys (`id` vs. `nutrient_nbr`) & three kcal IDs:** FDC assigns surrogate `nutrient.id` (`1003` protein, `1004` fat, `1005` carb, `1008` energy, `1079` fiber, `1063` sugars, `1258` sat fat, `1093` sodium, `1092` potassium) alongside legacy `nutrient_nbr` (`203`, `204`, `205`, `208`, `291`, `269`, `606`, `307`, `306`) [45]. Foundation Foods often omit `1008` and publish `2047` (*Atwater General Factors*, `957`) and/or `2048` (*Atwater Specific Factors*, `958`) — confirmed by OpenNutriTracker's production bug `#252` ("missing required kcal") [45]. Vitamins also split by unit basis (Vitamin A `1106` µg RAE vs. `1104` IU; Vitamin D `1114` µg vs. `1110` IU) [45].
  2. **Branded Foods NLEA rounding distortion:** USDA's official Branded Foods documentation explicitly warns that FDA NLEA label rounding (especially on small serving sizes like cooking sprays, spices, or dressings) introduces large errors when scaled to per-100 g/100 mL and turns sub-threshold nutrients into false zeros [36].
  3. **Duplicate GTIN/UPC rows in Branded CSVs:** Every manufacturer label update creates a new `fdc_id` while retaining older revisions; bulk importers must deduplicate by `gtin_upc` taking the newest publication date / max `fdc_id` [36].
- **Portion Model Worth Copying:** `food_portion.csv` (`fdc_id`, `seq_num`, `amount`, `measure_unit_id`, `portion_description`, `modifier`, `gram_weight`) joined to `measure_unit.csv` cleanly separates countable household quantities from exact decimal gram weights [34][35].

### 3. Open Food Facts (OFF)

- **API & Bulk Formats:** **API v3.6 is current** (API v2 is officially deprecated [37]). Data is licensed under **ODbL (Open Database License)** and distributed via REST API, JSONL/MongoDB dumps, and columnar **Apache Parquet** exports on Hugging Face [37]. Payloads expose `nutrition_data_per` (`100g` vs. `serving`), `no_nutrition_data`, `_prepared` variants, field-level `blame=1` edit provenance, and multilingual `product_name_<lang>` keys [37].
- **Production Data-Quality Traps (Verified Directly in `DataQualityFood.pm` [38] & Client DTOs [46]):**
  1. **Polymorphic JSON types:** Nutriment values (`energy-kcal_100g`, `fat_100g`, etc.) arrive as `String`, `int`, `double`, or `null` [46] — strict JSON parsers crash without numeric coercion.
  2. **Unit & label inversions:** OFF's own server validator (`DataQualityFood.pm`) explicitly detects `-energy-value-in-kcal-and-kj-are-reversed`, `-energy-value-in-kcal-greater-than-in-kj`, `-energy-value-in-kcal-does-not-match-value-in-kj`, `-salt-does-not-match-sodium` (`salt = sodium × 2.5`), `-saturated-fat-greater-than-fat`, `-sugars-plus-starch-greater-than-carbohydrates`, `en:nutrition-value-total-over-105`, `en:nutrition-data-per-serving-missing-serving-size`, and `en:serving-quantity-over-product-quantity` [38].
  3. **Actionable Rule:** Never ingest OFF nutriments blindly; inspect `data_quality_errors_tags`, verify Atwater energy consistency (`4P + 4C + 9F`), and cross-check against the physical package label when available.

### 4. European / Non-US Open Food Tables & INFOODS / EuroFIR Normalization

| Database | Country / Publisher | Latest Edition & Size | Access Format | License | Notable Schema / Provenance Features |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **CIQUAL 2025** [39] | France (ANSES) | **2025** (released 2025-11-19; supersedes 2020's 3,484 foods) | XML / Excel via `recherche.data.gouv.fr` (`doi:10.57745/RDMHWY`) | **Licence Ouverte / Etalab 2.0** (CC BY-compatible) | Available carbs (`CHOAVL`), confidence codes, `traces` / `< X` / `-` notation [39]. |
| **Livsmedelsverket** [40] | Sweden (Swedish Food Agency) | **2026-06** (2,606 foods, 50+ nutrients) | Live **REST API v1** (JSON, EN & SV) + Excel | **CC BY 4.0** | Native **EuroFIR** `euroFIRkod`, plus explicit `vardetypkod`: `LZ` (Logical Zero), `BL` (Below Limit of Detection), `BE` (Best Estimate), and analytical method metadata [40]. |
| **CoFID 2021** [41] | UK (PHE / OHID, McCance & Widdowson) | **2021** (4.42 MB Excel) | Bulk Excel on GOV.UK | **Open Government Licence v3.0** | Explicitly distinguishes `0` (zero), `Tr` (trace), and `N` (known present in significant amounts, no reliable value) [41][44]. |
| **BLS 4.0** [42] | Germany (Max Rubner-Institut) | **4.0** (released **Dec 2025**, 7,140 foods, 138 nutrients) | Open download (`blsdb.de`, DOI `10.25826/Data20251217-134202-0`) | **CC BY 4.0** (newly open; formerly paid) | Curated German/Central European generic foods, including modern vitamin forms [42]. |
| **Other regional / ethnic national tables** [47] | Many non-US regions (FAO/INFOODS catalog) | Varies (often print-only or non-API PDFs) | Frequently no official open REST API or CSV portal *(unverified across all regions)* | Often copyrighted print or restricted | Leaves genuine gaps for regional and ethnic home-cooked dishes missing from USDA/CNF; cover via personal food lists, recipes, and OFF for retail barcodes [47]. |

- **The Multi-DB Normalization Trap (`CHOCDF` vs. `CHOAVL`):** FAO/INFOODS tagnames [43] and EuroFIR component identifiers [40] make aligning protein (`PROCNT`), fat (`FAT`), saturated fat (`FASAT`), fiber (`FIBTG`), sugars (`SUGAR`), sodium (`NA`), and potassium (`K`) clean across CNF, USDA, CIQUAL, Livsmedelsverket, CoFID, and BLS. **Carbohydrate is the critical exception [43][44]:**
  - **North America (USDA, CNF, US/CA labels):** `CHOCDF` = *Total Carbohydrate by difference* (`100 - water - protein - fat - ash - alcohol`), which **includes dietary fiber (`FIBTG`)** [43][44].
  - **Europe / UK (CIQUAL, Livsmedelsverket, CoFID, BLS, EU labels):** `CHOAVL` = *Available Carbohydrate* (sugars + starch), which **excludes dietary fiber (`FIBTG`)** [43][44].
  - Merging `CHOCDF` and `CHOAVL` into one untyped `carbs_g` column either double-counts fiber on European entries when computing total carbs or under-counts available carbs on North American entries (breaking net-carb and glycemic tracking). Every ingested food MUST record its source carbohydrate basis (`carb_basis = 'total_by_difference' | 'available'`) and normalize into explicit `carbs_total_g`, `carbs_available_g`, and `fiber_g` fields.

---

## Dimension 4: Recommended Domain-Model Blueprint & CLI/API Checklist

### Entity-Relationship Blueprint

```mermaid
erDiagram
    FOODS ||--o{ FOOD_ALIASES : "named_by"
    FOODS ||--o{ FOOD_PORTIONS : "measured_as"
    FOODS ||--o{ FOOD_NUTRIENTS_EXT : "has_extra_nutrients"
    RECIPES ||--o{ RECIPE_VERSIONS : "versioned_by"
    RECIPE_VERSIONS ||--o{ RECIPE_INGREDIENTS : "composed_of"
    FOODS ||--o{ RECIPE_INGREDIENTS : "used_in"
    RECIPES ||--o{ RECIPE_INGREDIENTS : "nested_subrecipe"
    FOODS ||--o{ LOG_ENTRIES : "logged_as_snapshot"
    RECIPE_VERSIONS ||--o{ LOG_ENTRIES : "logged_as_snapshot"
    LOG_ENTRIES ||--o| LOG_ENTRIES : "supersedes"
    TARGET_SCHEDULES ||--o{ TARGET_NUTRIENT_BOUNDS : "defines_bounds"

    FOODS {
        text id PK
        text canonical_name
        text brand
        text barcode
        text food_kind "generic|branded|personal"
        real density_g_per_ml "nullable"
        text carb_basis "CHOCDF|CHOAVL"
        real energy_kcal_100g "nullable"
        real protein_g_100g "nullable"
        real carbs_total_g_100g "nullable"
        real carbs_available_g_100g "nullable"
        real fat_g_100g "nullable"
        real fiber_g_100g "nullable"
        real sugars_g_100g "nullable"
        real sat_fat_g_100g "nullable"
        real sodium_mg_100g "nullable"
        real potassium_mg_100g "nullable"
        text source_db "personal|label|cnf|fdc_foundation|fdc_sr|fdc_branded|off|ciqual|slv|bls|cofid"
        text source_external_id
        text source_revision
        text created_at
        text updated_at
    }

    FOOD_ALIASES {
        text id PK
        text food_id FK
        text alias
        text lang "en|ru|fr|de|..."
        text script "Latn|Cyrl|..."
        text alias_type "canonical|translation|colloquial|brand_short"
    }

    FOOD_PORTIONS {
        text id PK
        text food_id FK
        text label "1 medium egg"
        text english_label "LLM match key"
        real quantity "1.0"
        text unit_code "piece|tbsp|cup|slice|ml|pkg"
        real gram_weight "decimal grams"
        text source "user|cnf|fdc|label"
    }

    FOOD_NUTRIENTS_EXT {
        text food_id FK
        text infoods_tag PK "e.g. VITD, CA, FE, CHOLE"
        real value_per_100g "nullable"
        text unit "mg|ug|g"
        text value_type "measured|logical_zero|trace|below_lod|imputed"
    }

    RECIPES {
        text id PK
        text canonical_name
        text current_version_id
        text created_at
    }

    RECIPE_VERSIONS {
        text id PK
        text recipe_id FK
        int version_num
        real raw_total_g
        real cooked_yield_g "nullable; falls back to raw_total_g"
        real servings_count "nullable"
        real energy_kcal_100g "computed per 100g cooked"
        real protein_g_100g
        real carbs_total_g_100g
        real carbs_available_g_100g
        real fat_g_100g
        real fiber_g_100g
        text created_at
    }

    RECIPE_INGREDIENTS {
        text id PK
        text recipe_version_id FK
        text food_id FK "nullable XOR sub_recipe_version_id"
        text sub_recipe_version_id FK "nullable; DAG cycle check"
        real gram_weight
        text display_amount_text
    }

    LOG_ENTRIES {
        text id PK "UUIDv7"
        text entry_group_id "logical entry identity"
        int version "monotonic >= 1"
        text supersedes_id FK "nullable"
        int is_active "1=current, 0=superseded/deleted"
        text eaten_at "ISO-8601 with zone offset"
        text eating_date "YYYY-MM-DD logical day"
        text meal_label "nullable free/enum tag"
        text food_id FK "nullable provenance ref"
        text recipe_version_id FK "nullable provenance ref"
        text snapshot_name
        real input_qty
        text input_unit
        real resolved_grams
        text amount_source "scale|package_label|tray_slip|piece_count|photo_estimate|manual_estimate"
        text nutrient_source "personal_food|package_label|home_recipe|national_db|crowd_db|ai_estimate"
        real energy_kcal "nullable snapshot"
        real protein_g "nullable snapshot"
        real carbs_total_g "nullable snapshot"
        real carbs_available_g "nullable snapshot"
        real fat_g "nullable snapshot"
        real fiber_g "nullable snapshot"
        real sugars_g "nullable snapshot"
        real sat_fat_g "nullable snapshot"
        real sodium_mg "nullable snapshot"
        real potassium_mg "nullable snapshot"
        text notes
        text created_at
    }

    TARGET_SCHEDULES {
        text id PK
        text effective_from "YYYY-MM-DD"
        text effective_to "nullable YYYY-MM-DD"
        text day_type "default|training|rest|custom"
        text notes
    }

    TARGET_NUTRIENT_BOUNDS {
        text schedule_id FK
        text nutrient_key PK "energy_kcal|protein_g|fiber_g|..."
        real min_value "nullable floor"
        real target_value "nullable aim"
        real max_value "nullable ceiling"
    }
```

### Core Invariants & Arithmetic Rules

1. **Per-100 g canonical invariant:** Every `FOODS` and `RECIPE_VERSIONS` row stores nutrients per 100 g edible mass. Liquids store `density_g_per_ml` (default `1.0` only for water-like aqueous liquids when explicitly tagged; oils ~`0.91–0.92`, honey ~`1.42` must use food-specific density rather than `1 mL = 1 g`) [29].
2. **Cooked-yield mass conservation:** For any `RECIPE_VERSIONS`, let `Y = coalesce(cooked_yield_g, raw_total_g)` where `Y > 0`. For every non-water nutrient `k`, `recipe_k_per_100g = (sum_i(ing_i.gram_weight * ing_i.k_per_100g / 100.0) / Y) * 100.0` [2]. If any ingredient has `NULL` for nutrient `k`, flag partial coverage on the recipe rather than silently coercing `NULL` to `0` [4][22]. Prevent cycles (`sub_recipe_version_id` DAG check) [29].
3. **Immutable snapshot + monotonic amendment:** `LOG_ENTRIES` rows are **append-only**. Amending an entry ("ate half", "actually 150 g") inserts a new row with the same `entry_group_id`, `version = prev + 1`, `supersedes_id = prev.id`, `is_active = 1`, and flips `prev.is_active = 0` (mirroring HealthKit [15] and Health Connect [17]). Deleting ("undo") writes a tombstone or sets `is_active = 0` without destroying audit history.
4. **Never persist mutable daily totals:** Always compute daily, meal, and multi-day averages via SQL/code aggregation over `WHERE is_active = 1`, excluding days with zero active entries from period averages [26]. Return **both** the summed value and coverage ratio per nutrient (e.g., `{"fiber_g": 24.5, "known_items": 5, "total_items": 6}`) so missing values never masquerade as zeros [4][40][41].
5. **Dual provenance required on every log row:** Reject any `log add` call missing `amount_source` or `nutrient_source` [44].
6. **Ingestion validator gate (borrowed from `DataQualityFood.pm` [38] & `USDA BFPD` [36]):** Before saving any imported or OCR-parsed food, run deterministic sanity checks:
   - Coerce polymorphic stringified numbers safely [46].
   - Reject or flag `protein + carbs_total + fat > 105 g` per 100 g (`en:nutrition-value-total-over-105` [38]).
   - Verify `saturated_fat <= fat`, `sugars <= carbs_total` (or `carbs_available`), and `energy_kcal` within tolerance of Atwater estimate (`4P + 4C_avail + 2*fiber + 9F`, flagging kJ/kcal inversions where `kcal > 950` per 100 g [38]).
   - Normalize `salt_g` ↔ `sodium_mg` via `sodium_mg = salt_g * 400` (`salt = sodium × 2.5`) and flag mismatches [38].
   - Require explicit `carb_basis` (`CHOCDF` vs. `CHOAVL`) and compute the complementary field when `fiber_g` is known (`carbs_available = max(0, carbs_total - fiber)` for `CHOCDF`; `carbs_total = carbs_available + fiber` for `CHOAVL`) [43][44].
   - On USDA FDC imports, resolve kcal via fallback chain `1008 -> 2048 -> 2047` (converting `1062` kJ ÷ 4.184 only if all kcal IDs are absent) [35][45].

### CLI / API Contract Checklist (LLM-Safe, Deterministic Surface)

- **`food search <query>`**: Queries `FOOD_ALIASES` + `FOODS.canonical_name` via FTS5 `trigram` (with `LIKE`/prefix fallback for `<3` Unicode char queries [30]), ranking `personal_food` > `home_recipe` > curated national DB (`cnf`/`fdc_foundation`/`fdc_sr`/`bls`/`ciqual`) > `crowd_db`. Returns `food_id`, `canonical_name`, matched alias, `source_db`, per-100 g core macros, `carb_basis`, and available `portions` (including `english_label` [23]).
- **`food upsert` / `food alias add`**: Deterministic creation/update of personal foods with mandatory `carb_basis`, optional `density_g_per_ml`, and automatic validation gate checks [38].
- **`recipe create` / `recipe revise`**: Creates a new immutable `RECIPE_VERSIONS` row (never mutating prior versions), accepts raw ingredient weights + optional `cooked_yield_g` + optional `servings_count`, validates acyclic sub-recipe graph, and returns computed per-100 g cooked nutrients and missing-nutrient warnings [2][7][25][29].
- **`log add`**: Accepts `food_id` OR `recipe_id` (resolves to `current_version_id`) OR ad-hoc estimate payload, `qty` + `unit` (resolved via `FOOD_PORTIONS` / global units / `density_g_per_ml`), `amount_source`, `nutrient_source`, optional `eaten_at` (ISO-8601 + offset), optional `eating_date` (defaults to local date of `eaten_at`, explicitly overridable for post-midnight snacks [6][16]), and optional `meal_label`. Code performs all scaling arithmetic, snapshots computed nutrients, and returns the created `UUIDv7` `id` and `entry_group_id`.
- **`log amend <entry_group_id>` / `log undo <entry_group_id>`**: Supports deterministic delta edits (`--scale 0.5` for "ate half", `--grams 150` for "actually 150 g", `--eating-date YYYY-MM-DD`, `--amount-source`) by appending `version + 1` with `supersedes_id` and recomputing nutrients from the snapshotted per-100 g rates (or specified food/recipe) [15][17].
- **`log explode <entry_group_id>`**: Replaces a logged recipe snapshot with individual `LOG_ENTRIES` rows for its constituent ingredients (scaled by `logged_grams / yield_g`), preserving `supersedes_id` audit trail (Cronometer/MacroFactor pattern [3][7]).
- **`target set`**: Appends a new `TARGET_SCHEDULES` row (`effective_from`, optional `day_type`, nullable `min`/`target`/`max` bounds per nutrient) and automatically closes any overlapping prior schedule's `effective_to = effective_from - 1 day` — never mutating historical schedules [5][21].
- **`summary day <date>` / `summary range <from> <to>`**: Computes totals dynamically from `is_active = 1` entries grouped by `eating_date`, evaluates against the target schedule in force on each `eating_date`, reports `(value, known_items/total_items)` coverage, provenance breakdown (`% weighed` vs. `% estimated`), and excludes unlogged days from averages [4][26].

---

## Cross-Dimension Insights

1. **AI-agent logging intensifies two latent schema bugs that human UIs mask.** First, OpenNutriTracker's `#1157` comment proves that LLMs naturally emit English portion tokens (`"1 medium slice"`) even when the user speaks another language — requiring dual `(display_label, english_match_key)` on portions [23] plus a dedicated `food_aliases` table with script-agnostic trigram indexing (`Latn` + `Cyrl`) [30]. Second, because LLMs can rapidly log or import foods from mixed regional sources (CNF, USDA, OFF, EU labels), untyped `carbs_g` merging (`CHOCDF` vs. `CHOAVL` [43][44]) and USDA's `1008`/`2047`/`2048` energy ID split [45] will silently corrupt totals unless enforced at the schema and CLI ingestion boundary.
2. **Newly open European national databases (2025–2026) materially change the offline-first reference strategy.** With Germany's **BLS 4.0** (7,140 foods, 138 nutrients) moving to **CC BY 4.0** in December 2025 [42], France releasing **CIQUAL 2025** under Etalab 2.0 [39], Sweden serving **Livsmedelsverket** via CC BY 4.0 REST API with EuroFIR value-type provenance [40], and USDA **Foundation + SR Legacy** weighing only ~10.8 MB zipped CSV [34], a local-first open-source tracker can ship or opt-in fetch high-curation lab databases across North America and Europe with zero commercial licensing fees — reserving noisy crowdsourced/branded sources (`OFF` [38], `USDA Branded` [36]) strictly for barcode lookups behind an ingestion sanity validator.
3. **EuroFIR value-type codes solve the UX tension between Cronometer's hidden micros and OpenNutriTracker's `?? 0` coercion.** Adopting a lightweight value-type tag (`measured`, `logical_zero`, `trace`, `imputed`, plus `NULL` for unknown — distilled from Livsmedelsverket [40] and CoFID [41]) lets Platelog distinguish "chicken breast genuinely has 0 g fiber (`logical_zero`)" from "this packaged snack label omitted potassium (`NULL`)" and display honest coverage fractions on every daily digest.

---

## Recommendations

1. **Adopt the canonical per-100 g + versioned-snapshot ER blueprint in the Architecture Spine (`Winston`).** Commit to per-100 g canonical storage, decoupled `FOOD_PORTIONS`, `RECIPE_VERSIONS` with `cooked_yield_g`, append-only `(entry_group_id, version)` `LOG_ENTRIES` snapshots, and dynamic daily aggregation. *Confidence: high* (corroborated across Cronometer [2][3], MacroFactor [7], Apple HealthKit [15], Android Health Connect [17], wger [20], OpenNutriTracker [22][25][26], Waistline [28], and Tandoor [29]).
2. **Mandate dual provenance (`amount_source` + `nutrient_source`) and `NULL`-preserving nutrient coverage in the PRD & CLI contract (`John`, `Winston`).** Make both provenance enums required fields on `log add`, forbid `NULL -> 0` coercion in sums without returning `(known_items / total_items)`, and ship deterministic `log amend --scale / --grams` commands so corrections never require LLM arithmetic. *Confidence: high* (grounded in Cronometer [4], OpenNutriTracker [22], Livsmedelsverket [40], CoFID [41], and cross-system gap analysis [44]).
3. **Standardize multi-DB ingestion on INFOODS tagnames with explicit `carb_basis` (`CHOCDF` vs. `CHOAVL`) and an ingestion sanity validator (`Winston`).** Bundle or support one-command offline import of **CNF 2015** + **USDA Foundation + SR Legacy** (~11 MB zipped [34]), optionally **BLS 4.0** (CC BY 4.0 [42]) / **CIQUAL 2025** [39] / **Livsmedelsverket** [40] for European coverage, and gate **Open Food Facts API v3.6** [37] + **USDA Branded** [36] behind `DataQualityFood.pm`-derived sanity checks [38] and polymorphic type coercion [46]. *Confidence: high* (verified directly against live APIs and production parser code [32][34][38][43][45][46]).
4. **De-risk ethnic, regional & home-cooked cuisine gaps in the Product Brief & Roadmap (`John`).** Treat personal food lists, multi-script `FOOD_ALIASES` (SQLite FTS5 `trigram` + `<3`-char fallback [30]), and low-friction cooked-yield recipes as P0 rather than expecting USDA/national DB APIs to cover ethnic or regional dishes in a user's cooking repertoire [47]. *Confidence: medium* on regional open-API gaps across FAO/INFOODS [47], *high* on the multilingual alias and recipe architecture [2][23][29][30].

---

## Open Questions & Design Forks for Winston / John

1. **Primary storage engine (`SQLite` vs. plain `CSV/JSONL/YAML` in Git):** This research proves relational constraints (FTS5 `trigram` over `FOOD_ALIASES`, acyclic `RECIPE_VERSIONS` joins, offline ~89 MB USDA Foundation+SR Legacy index, deterministic `log amend` queries) fit SQLite naturally, whereas human-inspectable Git diffs favor plain files. *Fork:* Should Platelog use **SQLite as primary store with deterministic JSONL/CSV Git export**, or **plain JSONL/YAML files as source of truth with a rebuildable local SQLite index**? (Needs storage-layer spike / ADR from Winston.)
2. **Canonical carbohydrate display convention for daily summaries & targets:** When a user logs both North American foods (`CHOCDF`, fiber included) and European foods (`CHOAVL`, fiber excluded), should Platelog's primary daily "Carbs" headline display **Total Carbs (`CHOCDF`)** or **Available / Net Carbs (`CHOAVL`)** (relevant for glycemic/diabetes tracking), while always storing both + `fiber_g`? (Product/clinical UX decision for John.)
3. **Core nutrient columns vs. extended nutrient table cutoff:** Which exact nutrients belong as first-class columns on `FOODS` and `LOG_ENTRIES` (`energy_kcal`, `protein_g`, `carbs_total_g`, `carbs_available_g`, `fat_g`, `fiber_g`, plus `sugars_g`, `sat_fat_g`, `sodium_mg`, `potassium_mg`?) versus living in `FOOD_NUTRIENTS_EXT` keyed by INFOODS tagname? (Schema ergonomics decision for Winston/John.)
4. **Logical eating day cutoff rule (`eating_date`):** Should `eating_date` default strictly to the calendar date of `eaten_at` (with explicit `--eating-date` override for 1:30 AM snacks), or support a configurable user "day rollover hour" (e.g., 04:00 AM)? (UX decision for John.)
5. **Regional / ethnic reference seed data:** Because many regional food composition tables remain print-only or lack open machine-readable APIs [47], should Platelog ship with only core open national tables (relying on user-curated personal foods + recipes + OFF barcodes for ethnic/regional dishes), or make optional regional EuroFIR/INFOODS packs (such as CC BY 4.0 German **BLS 4.0** [42] or CIQUAL 2025 [39]) pluggable per user? (Needs targeted dataset coverage check.)

---

## Source Appendix

| ID | Claim / Finding Supported | Publisher | Pub Date | Accessed | Confidence |
| :--- | :--- | :--- | :--- | :--- | :--- |
| [1] | Cronometer lab-analyzed DBs (NCCDB, USDA SR28, CNF, IFCDB) vs. label-only user submissions | [Cronometer Support](https://support.cronometer.com/hc/en-us/articles/55829140616212-Data-Sources) | 2026-11-24 | 2026-12-01 | high |
| [2] | Cronometer Set Cooked Recipe Weight subtracts mass delta from water while conserving non-water nutrients | [Cronometer Support](https://support.cronometer.com/hc/en-us/articles/4406291608724-Set-Cooked-Recipe-Weight) | 2026-11 | 2026-12-01 | high |
| [3] | Cronometer "Update Old Entries" retroactively mutates diary history with no built-in undo; "Edit a Copy" / "Explode Recipe" workarounds | [Cronometer Community Forum (Staff)](https://forums.cronometer.com/discussion/3904/accidently-update-d-past-entries-with-an-updated-recipe-how-do-i-undo-that) | 2020-12 | 2026-12-01 | high |
| [4] | Cronometer hides sparsely populated micronutrients by default because missing DB values deflate tracked totals | [Cronometer Support](https://support.cronometer.com/hc/en-us/articles/360000329986-Are-there-nutrients-missing-from-Cronometer) | 2026-11-26 | 2026-12-01 | high |
| [5] | Cronometer Macro Scheduler named target templates, day-of-week scheduling, and retroactive edit risk | [Cronometer Support](https://support.cronometer.com/hc/en-us/articles/4406120372244-Mobile-Targets-Macro-Scheduler) | 2026-11-29 | 2026-12-01 | high |
| [6] | MacroFactor timeline-based food log replaces rigid Breakfast/Lunch/Dinner meal buckets | [MacroFactor](https://macrofactor.com/timeline-based-food-logger/) | 2024-09-25 | 2026-12-01 | high |
| [7] | MacroFactor enforces snapshot isolation on logged recipes and custom foods so edits never mutate past history | [MacroFactor Help Center](https://help.macrofactorapp.com/en/articles/240-does-editing-a-recipe-or-custom-food-item-affect-my-food-log-history) | 2026-12 | 2026-12-01 | high |
| [8] | MacroFactor coached programs model calorie floors, lower fat limits, carb caps, and day-of-week calorie shifting | [MacroFactor Help Center](https://help.macrofactorapp.com/en/articles/34-what-are-the-different-program-options-in-coached-mode) | 2026-12 | 2026-12-01 | high |
| [9] | MacroFactor Granular Export and Quick Export spreadsheets (no public developer REST API) | [MacroFactor Help Center](https://help.macrofactorapp.com/en/articles/68-export-your-data) | 2026-12 | 2026-12-01 | high |
| [10] | FatSecret `food.get.v5` adds derived 100 g/100 ml/1 oz servings with `serving_id=0` for Brand foods that cannot be logged via `food_entry.create` | [FatSecret Platform API Docs](https://platform.fatsecret.com/docs/v5/food.get) | 2026-12 | 2026-12-01 | high |
| [11] | FatSecret `food_entry.create` requires `food_id`, `serving_id`, `number_of_units`, and fixed `meal` bucket | [FatSecret Platform API Docs](https://platform.fatsecret.com/docs/v1/food_entry.create) | 2026-12 | 2026-12-01 | high |
| [12] | FatSecret `food_entries.get.v2` queries diary entries by epoch-day integer `date` (days since 1970-01-01) | [FatSecret Platform API Docs](https://platform.fatsecret.com/docs/v2/food_entries.get) | 2026-12 | 2026-12-01 | high |
| [13] | Nutritionix API v2 `/v2/natural/nutrients` schema (`serving_weight_grams`, `alt_measures`, `full_nutrients` by USDA `attr_id`, `include_subrecipe`, `consumed_at`, `timezone`) | [Syndigo / Nutritionix Developer Docs](https://docx.syndigo.com/developers/docs/natural-language-for-nutrients) | 2026-12 | 2026-12-01 | high |
| [14] | Apple HealthKit `HKCorrelationTypeIdentifier.food` groups dietary `HKQuantitySample`s with `HKMetadataKeyFoodType` | [Apple Developer Documentation](https://developer.apple.com/documentation/healthkit/hkcorrelationtypeidentifier/food) | 2026-12 | 2026-12-01 | high |
| [15] | Apple HealthKit atomic replacement of immutable samples via `(HKMetadataKeySyncIdentifier, HKMetadataKeySyncVersion)` | [Apple Developer Documentation](https://developer.apple.com/documentation/healthkit/hkmetadatakeysyncidentifier) | 2026-12 | 2026-12-01 | high |
| [16] | Android Health Connect `NutritionRecord` (1.1.0) nullable `Energy?`/`Mass?` nutrient fields, `startTime`/`endTime`, `ZoneOffset?`, `mealType` | [Android Developers](https://developer.android.com/reference/kotlin/androidx/health/connect/client/records/NutritionRecord) | 2026-10-26 | 2026-12-01 | high |
| [17] | Android Health Connect `Metadata` (`recordingMethod`, `clientRecordId`, `clientRecordVersion`) | [Android Developers](https://developer.android.com/reference/kotlin/androidx/health/connect/client/records/metadata/Metadata) | 2026-10-26 | 2026-12-01 | high |
| [18] | wger `Ingredient` per-100 g storage, `[0, 100]` validators, nullable secondary nutrients, source metadata, PostgreSQL `gin_trgm_ops` index | [wger-project/wger (GitHub)](https://github.com/wger-project/wger/blob/master/wger/nutrition/models/ingredient.py) | 2026-12 | 2026-12-01 | high |
| [19] | wger `IngredientWeightUnit` limits custom portions to integer grams (`IntegerField`) | [wger-project/wger (GitHub)](https://github.com/wger-project/wger/blob/master/wger/nutrition/models/ingredient_weight_unit.py) | 2026-12 | 2026-12-01 | high |
| [20] | wger `LogItem` uses `UUIDv7` PKs and live FKs to `Ingredient` and `IngredientWeightUnit` (`on_delete=CASCADE`) with no nutrition snapshot | [wger-project/wger (GitHub)](https://github.com/wger-project/wger/blob/master/wger/nutrition/models/log.py) | 2026-12 | 2026-12-01 | high |
| [21] | wger `NutritionPlan` models effective-dated `(start, end)` ranges and nullable `goal_*` fields | [wger-project/wger (GitHub)](https://github.com/wger-project/wger/blob/master/wger/nutrition/models/plan.py) | 2026-12 | 2026-12-01 | high |
| [22] | OpenNutriTracker `IntakeEntity` embeds `MealEntity` snapshots but coerces null nutriments to `0` (`?? 0`) in item getters | [simonoppowa/OpenNutriTracker (GitHub)](https://github.com/simonoppowa/OpenNutriTracker/blob/main/lib/core/domain/entity/intake_entity.dart) | 2026-12 | 2026-12-01 | high |
| [23] | OpenNutriTracker `MealPortionEntity` carries `(label, localized, englishLabel)` to reconcile LLM English portion names (`#1157`) with localized UI labels (`#966`) | [simonoppowa/OpenNutriTracker (GitHub)](https://github.com/simonoppowa/OpenNutriTracker/blob/main/lib/features/add_meal/domain/entity/meal_portion_entity.dart) | 2026-12 | 2026-12-01 | high |
| [24] | OpenNutriTracker `MealNutrimentsEntity` stores all-nullable per-100 g macro and micronutrient fields | [simonoppowa/OpenNutriTracker (GitHub)](https://github.com/simonoppowa/OpenNutriTracker/blob/main/lib/features/add_meal/domain/entity/meal_nutriments_entity.dart) | 2026-12 | 2026-12-01 | high |
| [25] | OpenNutriTracker `RecipeEntity.toMealEntity()` adapts `totalWeightG` and `aggregatedNutrimentsPer100` into the shared food snapshot pipeline | [simonoppowa/OpenNutriTracker (GitHub)](https://github.com/simonoppowa/OpenNutriTracker/blob/main/lib/core/domain/entity/recipe_entity.dart) | 2026-12 | 2026-12-01 | high |
| [26] | OpenNutriTracker `TrackedDayEntity` nullable per-day goals and `#1254` bug where persisted NaN running totals stay corrupted on disk | [simonoppowa/OpenNutriTracker (GitHub)](https://github.com/simonoppowa/OpenNutriTracker/blob/main/lib/core/domain/entity/tracked_day_entity.dart) | 2026-12 | 2026-12-01 | high |
| [27] | Waistline IndexedDB (`waistlineDb` v34) schema separating `foodList`, `diary`, `meals`, and `recipes` | [davidhealey/waistline (GitHub)](https://github.com/davidhealey/waistline/blob/master/www/assets/js/db-handler.js) | 2026-12 | 2026-12-01 | high |
| [28] | Waistline `flattenItem()` stores live `{id, portion, quantity, type}` references dynamically resolved at render time | [davidhealey/waistline (GitHub)](https://github.com/davidhealey/waistline/blob/master/www/activities/foods-meals-recipes/js/foods-meals-recipes.js) | 2026-12 | 2026-12-01 | high |
| [29] | Tandoor Recipes `UnitConversion` (nullable `food` FK), nested `Step.step_recipe` / `Food.recipe`, nullable `Property`, `Automation(FOOD_ALIAS)`, and trigram search | [TandoorRecipes/recipes (GitHub)](https://github.com/TandoorRecipes/recipes/blob/develop/cookbook/models.py) | 2026-12 | 2026-12-01 | high |
| [30] | SQLite FTS5 `trigram` tokenizer (`case_sensitive`, `remove_diacritics`, `<3` Unicode char limit, `LIKE`/`GLOB` interaction) | [SQLite Documentation](https://www.sqlite.org/fts5.html) | 2026-12 | 2026-12-01 | high |
| [31] | Health Canada CNF API Guide (endpoints, EN/FR parameters, no search endpoint, response structures) | [Health Canada](https://produits-sante.canada.ca/api/documentation/cnf-documentation-en.html) | 2026-12 | 2026-12-01 | high |
| [32] | Health Canada CNF live API (`nutrientname` 152 rows with INFOODS `tagname`, `nutrient_name_id` vs `nutrient_code` divergence, `conversion_factor_value` as 100 g multiplier) | [Health Canada CNF Live API](https://food-nutrition.canada.ca/api/canadian-nutrient-file/nutrientname/?lang=en&type=json) | 2026-12 | 2026-12-01 | high |
| [33] | Canadian Nutrient File 2015 bulk relational release and Open Government Licence – Canada | [Government of Canada Open Portal](https://open.canada.ca/data/en/dataset/a289fd54-060c-4a96-9fcf-b1c6e706426f) | 2015 | 2026-12-01 | high |
| [34] | USDA FoodData Central Oct 2026 release dates, dataset types, and exact CSV/JSON download sizes | [USDA Agricultural Research Service](https://fdc.nal.usda.gov/download-datasets/) | 2026-11-19 | 2026-12-01 | high |
| [35] | USDA FoodData Central REST API guide (free `api.data.gov` key, 1,000 req/hr/IP limit, search/detail endpoints) | [USDA Agricultural Research Service](https://fdc.nal.usda.gov/api-guide/) | 2026-12 | 2026-12-01 | high |
| [36] | USDA Global Branded Food Products Database documentation (NLEA label rounding distortion on per-100 g values & duplicate historical GTINs) | [USDA Agricultural Research Service](https://fdc.nal.usda.gov/docs/BFPDB_Doc_Aug2018.pdf) | 2018-08 | 2026-12-01 | high |
| [37] | Open Food Facts API v3.6 current / v2 deprecated, ODbL license, `nutrition_data_per`, `_prepared`, `blame=1`, Parquet/JSONL dumps | [Open Food Facts Developer Docs](https://openfoodfacts.github.io/openfoodfacts-server/api/) | 2026-12 | 2026-12-01 | high |
| [38] | Open Food Facts production validator (`DataQualityFood.pm`) tags for kJ/kcal reversals, salt/sodium mismatches, macros > 105 g, and serving-size errors | [openfoodfacts/openfoodfacts-server (GitHub)](https://github.com/openfoodfacts/openfoodfacts-server/blob/main/lib/ProductOpener/DataQualityFood.pm) | 2026-12 | 2026-12-01 | high |
| [39] | French ANSES CIQUAL 2025 food composition table under Etalab Open Licence 2.0 (superseding CIQUAL 2020) | [ANSES / Recherche Data Gouv](https://doi.org/10.57745/RDMHWY) | 2025-11-19 | 2026-12-01 | high |
| [40] | Swedish Livsmedelsverket REST API v1 (2,606 foods, CC BY 4.0, EuroFIR `euroFIRkod`, value-type codes `LZ`/`BL`/`BE`) | [Livsmedelsverket Open Data Portal](https://dataportal.livsmedelsverket.se/livsmedel/swagger/index.html) | 2026-06-29 | 2026-12-01 | high |
| [41] | UK McCance & Widdowson CoFID 2021 under Open Government Licence v3.0 (4.42 MB Excel, `0`/`Tr`/`N` coding) | [Public Health England / GOV.UK](https://www.gov.uk/government/publications/composition-of-foods-integrated-dataset-cofid) | 2021-03-19 | 2026-12-01 | high |
| [42] | German BLS 4.0 (7,140 foods, 138 nutrients) released license-free under CC BY 4.0 | [Max Rubner-Institut (blsdb.de)](https://blsdb.de/download) | 2025-12-17 | 2026-12-01 | high |
| [43] | FAO/INFOODS component tagnames (`CHOCDF` total carbohydrate by difference vs. `CHOAVL` available carbohydrate, `FIBTG`) | [FAO / INFOODS](https://www.fao.org/infoods/infoods/standards-guidelines/food-component-identifiers-tagnames/en/) | 2022-10-20 | 2026-12-01 | high |
| [44] | FAO/INFOODS data-checking guidelines (carbohydrate-by-difference vs. available carbohydrate definitions, `N`/`Tr` conventions, and cross-system provenance gap context) | [FAO / INFOODS](https://www.fao.org/4/ap805e/ap805e.pdf) | 2012 | 2026-12-01 | high |
| [45] | Independent production verification of USDA FDC energy ID fallback (`1008` / `2047` / `2048`, issue `#252`) and Vitamin A/D unit-basis ID splits | [simonoppowa/OpenNutriTracker (GitHub)](https://github.com/simonoppowa/OpenNutriTracker/blob/main/lib/features/add_meal/data/dto/fdc/fdc_const.dart) | 2026-12 | 2026-12-01 | high |
| [46] | Independent production verification of Open Food Facts polymorphic nutriment JSON types (`String`, `int`, `double`, `null`) | [simonoppowa/OpenNutriTracker (GitHub)](https://github.com/simonoppowa/OpenNutriTracker/blob/main/lib/features/add_meal/data/dto/off/off_product_nutriments_dto.dart) | 2026-12 | 2026-12-01 | high |
| [47] | FAO/INFOODS regional food composition catalog (many regional/ethnic tables remain print-only or lack open machine-readable APIs) | [FAO / INFOODS](https://www.fao.org/infoods/infoods/tables-and-databases/europe/en/) | 2022-10 | 2026-12-01 | low (unverified) |

---

## Staleness Map

Computed via `recon_kit.py staleness` against Technical Research Pack freshness windows (`versions/compatibility`: 1 mo; `ecosystem`: 6 mo; `landscape`: 12 mo; `patterns`: 24 mo; reference date `2026-12-01`).

| Claim Summary | Source Refs | Class | Pub Date | Re-check Date | Status (`2026-12-01`) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| USDA Branded Foods NLEA rounding & duplicate GTIN documentation | [36] | `patterns` | 2018-08 | `2020-08-01` | Flagged stale by original pub date (behavior still current in Oct 2026 CSVs) |
| Gaps in open machine-readable regional/ethnic food composition APIs *(unverified)* | [47] | `landscape` | 2022-10 | `2023-10-01` | Stale / unverified — re-check before seeding regional DBs |
| FAO/INFOODS `CHOCDF` vs. `CHOAVL` tagname distinction | [43] | `patterns` | 2022-10 | `2024-10-01` | Flagged stale by page update date (stable international standard) |
| German BLS 4.0 CC BY 4.0 license & 7,140-food release | [42] | `versions/compatibility` | 2025-12 | `2026-01-01` | Re-check for BLS 4.x errata/point releases |
| Swedish Livsmedelsverket API v1 (2,606 foods, EuroFIR codes) | [40] | `versions/compatibility` | 2026-06 | `2026-07-01` | Re-check on next Livsmedelsverket dataset update |
| Android Health Connect `NutritionRecord` 1.1.0 API | [16] | `versions/compatibility` | 2026-10 | `2026-11-01` | Re-check on next Jetpack `connect-client` release |
| USDA FDC Oct 2026 Foundation + SR Legacy + Branded download sizes | [34] | `versions/compatibility` | 2026-11 | `2026-12-01` | Re-check at next semi-annual FDC release (Apr 2027) |
| Active API & client version claims (FatSecret v5, Nutritionix v2, HealthKit, SQLite FTS5, CNF API, OFF v3.6, OpenNutriTracker DTOs) | [10][13][15][30][32][37][45][46] | `versions/compatibility` | 2026-12 | `2027-01-01` | Fresh |
| Core architecture & schema pattern claims | [2][7][20][23][25][28][29][38][44] | `patterns` | 2026-11 / 2026-12 | `2028-11-01` / `2028-12-01` | Fresh |

**Earliest computed re-check date:** `2020-08-01` (legacy USDA BFPD specification publication date `[36]`); for active live APIs and dataset manifests verified on `2026-12-01`, the next scheduled refresh checkpoint is **`2027-01-01`** (1-month `versions/compatibility` window).
