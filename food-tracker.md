# Platelog — food tracker research notes

Notes from initial research, before any design. Nothing is built.

## Intent

A proper record of what is eaten: energy, protein, carbs, fat, fibre per item, per meal and per day, against targets. Input: a photo or a sentence to an AI agent (e.g. Claude running on a local folder or on a VPS with remote control). Packaged as a skill for a personal health assistant or thereabouts. 

## Decisions

- Build a self-hosted, open-source tool. Not a commercial app or third-party server.
- Should work in a "just a folder" scenario.
- Built for long-term daily use, not a short trial — reliable enough for metabolic/clinical tracking (e.g. blood sugar / diabetes management).
- Assumes access to a kitchen scale at home.
- Designed for real-world home cooking and repetitive diets, including non-US cuisines  where standard databases fall short.
- Treat it as proper software: design it cleanly before building.

## Guiding thoughts

1. **A photo does not give grams.** Vision models are off by about a third on calories from a meal photo, and worse on fat and carbs (numbers below). Portion size is the main error. The photo is for identifying the food and as the trigger to log; the amount has to come from somewhere better.
2. **Where the amount comes from, best first:** weighed on the scale; a package label (weight, count); an institutional/cafeteria tray slip (prints volumes); a count of standard pieces (2 eggs); an estimate from the photo. Record which one it was on every row.
3. **Where the nutrient numbers come from, best first:** the personal food list; a label; a recipe of the home dish; a food database for plain ingredients; an estimate. Record which one on every row. Every project that does this well tags the source.
4. **A personal food list is the core.** Foods eaten often get numbers per 100 g, checked once. With a repetitive diet, 30–50 entries should cover most of the intake within weeks, and estimating shrinks to the odd meal out.
5. **Home dishes need recipes.** Regional, ethnic, or family home-cooked dishes (soups, stews, dumplings, patties, curries, dressed salads, anything fried): standard US/national databases rarely have them as cooked, and a generic entry is someone else's recipe, which can differ by a factor of two with the meat, the oil and the dairy/sauces. Weigh the raw ingredients once and the finished pot once; that gives per 100 g of the user's version. After that a serving is one weighing.
6. **Code does the arithmetic.** Scaling per-100 g values and summing the day is for the CLI, not for the model's head. By-hand LLM arithmetic routinely produces wrong totals.
7. **Store the computed numbers on each row** at the time of logging. Later edits to the food list must not rewrite past days.
8. **Log what was eaten, not what was served or planned.** A photo before the meal is a request for advice; the entry comes after.
9. **Ask before logging only when it matters:** when an unknown would move the meal's numbers noticeably (cooking oil, sauce, portion, what is in a drink). One question, not a quiz. Otherwise log with the source marked as an estimate.
10. **Friction decides whether it lasts.** Logging must stay at a sentence of dictation, or it becomes the first thing dropped. Every design choice gets checked against that. Weighing a pot once per recipe is acceptable; weighing every ingredient of every meal is not.
11. **Targets are dated.** They change over time (e.g. changing clinical or training goals), so each target has a start date and the day is judged against the target in force that day.
12. **No invented medical targets.** Where no target is configured (e.g. carbs per meal/day without clinician guidance), record and show the values without setting an arbitrary limit.
13. **Days with no entries are missing, not zero.** Averages use logged days only.
14. **Tracking is not restriction.** Strict restriction and binges feed each other. The record is for knowing, and a binge gets logged like any other meal.
15. **Names in multiple languages.** Dictation may mix languages or scripts for the same staple (a local/ethnic name alongside its English equivalent); one food, one stored name, with alternative names/aliases attached.

## Open questions

- Layout of the data: files and columns for the eating record, the food list, recipes and targets (plain CSV/JSON/YAML in a Git repo, SQLite, or something else).
- Where meal detail lives: in the data file only, with any separate narrative log keeping only notable events (binges, late meals, reactions).
- Whether to keep the photos. Proposed: no; they bloat the Git repo and the rows are the record. Not confirmed.
- Which nutrients beyond energy, protein, carbs, fat and fibre: sugar, saturated fat, sodium (blood pressure), potassium?
- Liquids: record in mL or convert to grams.
- How corrections work ("ate half", "it was 150 g, not 100").
- How the instructions for the AI agent are packaged: an agent skill plus instructions in `AGENTS.md`.
- What a daily digest/summary shows about eating.
- Who cooks, and whether they will weigh a pot when a recipe is new.
- Travel and away-from-home days: restaurant meals, institutional meals, no scale.

## Food data sources

- **Canadian Nutrient File (Health Canada).** Free, no key. Verified against the live API: the food list has 5,690 foods, values are per 100 g. It has no search endpoint: download the list once and match names locally, then fetch one food's nutrients by its code.
  - Dataset page: [https://open.canada.ca/data/en/dataset/90a31d6a-9131-4f31-a156-cd1f3b2717fe](https://open.canada.ca/data/en/dataset/90a31d6a-9131-4f31-a156-cd1f3b2717fe)
  - API guide: [https://produits-sante.canada.ca/api/documentation/cnf-documentation-en.html](https://produits-sante.canada.ca/api/documentation/cnf-documentation-en.html) (not read; endpoints below found by trying them)
  - Food list: `https://food-nutrition.canada.ca/api/canadian-nutrient-file/food/?lang=en&type=json`
  - Nutrients of one food: `https://food-nutrition.canada.ca/api/canadian-nutrient-file/nutrientamount/?lang=en&type=json&id=FOOD_CODE`
  - Nutrient ids seen: 208 energy (kcal), 203 protein, 204 fat, 205 carbohydrate, 291 fibre, 269 sugars.
  - Covers plain meats, grains, dairy, and several regional staples. Example: code 842, chicken breast, meat only, roasted: 165 kcal, 31.0 g protein, 3.6 g fat per 100 g.
- **USDA FoodData Central.** Larger, US-centred, needs a free API key (the public `DEMO_KEY` answered a test search). Fallback for what the Canadian file lacks. [https://fdc.nal.usda.gov/](https://fdc.nal.usda.gov/)
- **Open Food Facts.** Crowd-sourced packaged products by barcode; quality varies by product. Useful for a barcode photo; a photo of the label itself is as good. [https://world.openfoodfacts.org/](https://world.openfoodfacts.org/)
- **Ethnic and regional cooked dishes:** none of the three covers most non-US cuisines as cooked dishes. Recipes cover this (thought 5).

## How accurate photo estimates are

- Nakagawa & Yamamoto, *Nutrients* 2026, "Prompt Engineering and Model Selection for LLM-Based Nutritional Estimation from Food Images": [https://pmc.ncbi.nlm.nih.gov/articles/PMC13306177/](https://pmc.ncbi.nlm.nih.gov/articles/PMC13306177/) (read)
  - Claude models on 1,463 US meal photos: median error about 33% for energy, 38% for protein, 36–38% for carbs, 44–47% for fat. The largest model was only 1–3 points better than the middle one.
  - Packaged food, per 100 g: about 19% for energy.
  - Portion size was the main source of error; mixed dishes (stews, curry on rice) were the hardest.
  - Asking the model to reason step by step did not help. Models gave confident numbers when unsure; the authors recommend showing the uncertainty.
  - Not tested there: a reference object for scale, a database lookup after identifying the food, text added by the user.
- Fridolfsson et al., 2025, "Performance Evaluation of 3 Large Language Models for Nutritional Content Estimation from Food Images": [https://pubmed.ncbi.nlm.nih.gov/41081011/](https://pubmed.ncbi.nlm.nih.gov/41081011/) (search summary only, not read). About 40% average error on weight and energy for ChatGPT and Claude; large portions systematically underestimated.
- "Model architecture dominates nutritional estimation accuracy in vision-language systems", *Scientific Reports* 2026: [https://www.nature.com/articles/s41598-026-58755-w](https://www.nature.com/articles/s41598-026-58755-w) (search summary only). Calorie error around 45–50% across the models tested.
- "Vision-Language Models for Image-Based Dietary Assessment: A Benchmark…", bioRxiv 2026: [https://www.biorxiv.org/content/10.64898/2026.07.26.740845v1.full](https://www.biorxiv.org/content/10.64898/2026.07.26.740845v1.full) (could not be fetched; not read).

## Prior art

All of these are small personal projects, most with zero or one star. Only the README pages were read, not the code. None is worth adopting whole; the patterns are worth copying.

Servers with a database that an AI assistant talks to:

- **macro-mcp** — [https://github.com/frictionlesscode/macro-mcp](https://github.com/frictionlesscode/macro-mcp). SQLite. Entries made of items; a saved-food library so "repeats log with exact stored numbers"; targets stored per date; trend statistics leave unlogged days out. Food photos are read in the chat and not stored. Its instructions for the model live in a separate `macro-coach` skill (not read).
- **eats** — [https://github.com/johnste/eats](https://github.com/johnste/eats). Postgres plus a web app. Foods stored per 100 g; each log entry keeps a snapshot of its numbers; goals are append-only with a start date. Sources ranked: own foods and label scans first, then a national food database (the Swedish one), then Open Food Facts by barcode. The assistant may edit only today and yesterday.
- **meal-tracker-mcp** — [https://github.com/scwambach/meal-tracker-mcp](https://github.com/scwambach/meal-tracker-mcp). Numbers come from the model's own knowledge, no database. Each item carries a confidence value and its assumptions. Rule for the model: ask before logging when unsure about something that would change the estimate (the cooking oil, a sauce, the portion, what is in a drink).
- **Nutrition MCP** — [https://nutrition-mcp.com/](https://nutrition-mcp.com/). Hosted, open source. Every value carries a source tag (USDA, Open Food Facts, you, estimate). Meals logged ingredient by ingredient. Missing values are estimated rather than shown as zero. Tracks added sugar, saturated fat, sodium and more besides the usual four.

Plain files plus instructions, inside an AI coding agent:

- **Meal-AI-template** — [https://github.com/IrinaSer/Meal-AI-template](https://github.com/IrinaSer/Meal-AI-template). A profile file, a CSV of frequently eaten foods with checked values, a log-meal skill, weekly digests. README in Russian. (Search summary only.)
- A nutrition coach built in Claude Code, write-up: [https://medium.com/@new_nomad/building-a-perimenopause-nutrition-coach-how-i-used-claude-code-to-track-my-way-back-to-health-402ec77e5791](https://medium.com/@new_nomad/building-a-perimenopause-nutrition-coach-how-i-used-claude-code-to-track-my-way-back-to-health-402ec77e5791). Profile and daily log in markdown. (Search summary only.)
- Published skills of the same kind (search summaries only): [https://skills.lc/RobertBrunhage/kellix/robertbrunhage-kellix-defaults-skills-nutrition-tracker-skill-md](https://skills.lc/RobertBrunhage/kellix/robertbrunhage-kellix-defaults-skills-nutrition-tracker-skill-md) (one markdown file per day, targets in a profile file, barcode lookup), [https://skills.lc/worthingtonjg/cron-skill/worthingtonjg-cron-skill-codex-skills-nutrition-tracker-skill-md](https://skills.lc/worthingtonjg/cron-skill/worthingtonjg-cron-skill-codex-skills-nutrition-tracker-skill-md) (daily diary grouped by meal, food catalogue in YAML), [https://aiskill.market/skills/track-nutrition](https://aiskill.market/skills/track-nutrition) (CSV plus a weekly summary).

Others found, not looked at closely: Oja ([https://github.com/sarworld/Oja](https://github.com/sarworld/Oja), watches a photo album), food-diary ([https://github.com/pkirilin/food-diary](https://github.com/pkirilin/food-diary)), caloriemate ([https://github.com/ignoxx/caloriemate](https://github.com/ignoxx/caloriemate)), Nutritheous ([https://nutritheous.com/](https://nutritheous.com/)), and a write-up on replacing MyFitnessPal with one MCP server ([https://hackernoon.com/i-replaced-myfitnesspal-and-other-apps-with-a-single-mcp-server-heres-how-i-did-it](https://hackernoon.com/i-replaced-myfitnesspal-and-other-apps-with-a-single-mcp-server-heres-how-i-did-it)).

Commercial apps (Cronometer, MacroFactor, MyFitnessPal) were not researched. Cronometer is known for good food data; from memory it has no API for personal accounts. Not checked.

## What the prior art agrees on

- One row per food item with its amount, not one line per meal.
- A personal list of foods with checked numbers.
- A source tag on every number.
- Numbers snapshotted at logging time.
- Targets with a start date.
- The model asks before logging only when the unknown matters.
- Unlogged days are excluded from averages.

Nobody in this set handles home recipes well, and nobody separates "how the amount is known" from "where the nutrient numbers come from". Both matter here.