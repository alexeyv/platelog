# Digest: Dimension 1 (Round 2) — Meal Timing, Sequencing, Protein Distribution & Database Coverage

**Dimension:** Clinical & metabolic signal-to-noise (meal timing/distribution) + food database & label coverage
**Accessed:** 2026-12-01
**Search surfaces:** NCBI PubMed E-utilities, live Health Canada CNF API, official US FDA / Canadian CFIA regulatory texts, web search

## Claims Extracted

- **Claim:** Late isocaloric eating (meals delayed ~4 hours into the late evening under tightly controlled diet, sleep, light, and activity) significantly increases hunger (p<0.0001), raises 24-h ghrelin:leptin ratio (p=0.006), lowers waketime energy expenditure (p=0.002) and core body temperature (p=0.019), and shifts adipose gene expression toward reduced lipolysis / increased adipogenesis.
  - **Source:** [15] Vujović et al., *Late isocaloric eating increases hunger, decreases energy expenditure, and modifies metabolic pathways in adults with overweight and obesity*
  - **Publisher / Type:** *Cell Metabolism* (Peer-reviewed randomized controlled crossover trial)
  - **Pub date:** 2022-10 | **Accessed:** 2026-12-01 | **URL:** https://pubmed.ncbi.nlm.nih.gov/36198293/
  - **Confidence:** high (mechanistic RCT; n=16 laboratory trial) | **Class:** empirical-clinical

- **Claim:** Meal sequencing (eating vegetables/protein before carbohydrates) acutely lowers early postprandial glucose (at 30 min: -1.21 mmol/L; at 60 min: -0.52 mmol/L across 18 RCTs) and insulin, and reduces postprandial excursions in diabetes (6 studies, n=144); however, 120-min glucose rebounds higher, and 2026 systematic reviews rate certainty as low to very low (high/moderate RoB; scarce long-term HbA1c trials).
  - **Source:** [16] *Effect of eating vegetables before carbohydrates on glucose, insulin and glycemic control*, *Clinical Nutrition* (2026-11, https://pubmed.ncbi.nlm.nih.gov/42748597/); [17] *The Impact of Macronutrient Ordering on Postprandial Glycaemic Control in Diabetes*, *Endocrinology, Diabetes & Metabolism* (2026-05, https://pubmed.ncbi.nlm.nih.gov/42045803/)
  - **Publisher / Type:** Peer-reviewed systematic reviews & meta-analysis
  - **Pub date:** 2026-11 / 2026-05 | **Accessed:** 2026-12-01
  - **Confidence:** medium (consistent acute direction, low/very low GRADE certainty for chronic outcomes) | **Class:** empirical-clinical

- **Claim:** Total daily protein intake (breakpoint ~1.6 g/kg/d for resistance-trained fat-free mass gains across 49 RCTs, n=1,863) dominates over within-day meal distribution; systematic review (Hudson 2020) finds evidence for "optimal" even protein distribution limited and inconsistent, and a 2023 quadruple-isotope tracer RCT (Trommelen et al.) shows a 100 g protein bolus yields a greater and more prolonged (>12 h) anabolic response than 25 g with negligible oxidation increase, refuting a rigid 20–30 g/meal cap.
  - **Source:** [18] Hudson et al., *Nutrients* (2020-05, https://pubmed.ncbi.nlm.nih.gov/32429355/); [19] Trommelen et al., *Cell Reports Medicine* (2023-12, https://pubmed.ncbi.nlm.nih.gov/38118410/); [20] Morton et al., *BJSM* (2018-03, https://pubmed.ncbi.nlm.nih.gov/28698222/)
  - **Publisher / Type:** Peer-reviewed review, isotope RCT, and meta-analysis
  - **Pub date:** 2020-05 / 2023-12 / 2018-03 | **Accessed:** 2026-12-01
  - **Confidence:** high | **Class:** empirical-clinical

- **Claim:** Direct inspection of Health Canada's live Canadian Nutrient File (CNF) API (152 nutrient types) confirms CNF tracks Energy (208), Protein (203), Total Fat (204), Carbohydrate (205), Total Dietary Fibre (291), Total Sugars (269), Alcohol (221), Sodium (307), Potassium (306), Saturated Fat (606), Trans Fat (605), MUFA (645), and PUFA (646), but contains **zero nutrient fields for Added/Free Sugars and zero fields for Soluble or Insoluble Fibre**. Canadian nutrition researchers (Rana et al., *Nutrients* 2021) had to develop custom imputation algorithms to estimate free sugars in CNF.
  - **Source:** [21] Health Canada CNF API (live query 2026-12-01, https://food-nutrition.canada.ca/api/canadian-nutrient-file/nutrientname/?lang=en&type=json); [22] *Free Sugars Consumption in Canada*, *Nutrients* (2021-04, https://pubmed.ncbi.nlm.nih.gov/33925303/)
  - **Publisher / Type:** Official government API + Peer-reviewed study
  - **Pub date:** 2015 (active 2026) / 2021-04 | **Accessed:** 2026-12-01
  - **Confidence:** high | **Class:** database-coverage

- **Claim:** Regulatory labeling mandates diverge across borders: both US FDA (21 CFR 101.9) and Canadian CFIA (FDR B.01.401) mandate Energy, Total Fat, Saturated Fat, Trans Fat, Total Carbohydrate, Fibre, Total Sugars, Protein, Sodium, and **Potassium**; however, **Added Sugars** is mandatory on US FDA labels but **omitted** from Canadian Nutrition Facts tables (Canada instead groups sugars in the ingredient list and gives %DV for Total Sugars). Soluble/insoluble fibre and MUFA/PUFA are voluntary on both US and Canadian labels, and USDA FoodData Central (SR Legacy/Foundation Foods) has widespread analytical missingness for soluble fibre and historical SR Legacy gaps for added sugars.
  - **Source:** [23] Fukagawa et al., *USDA's FoodData Central*, *AJCN* (2022-03, https://pubmed.ncbi.nlm.nih.gov/34893796/); [24] US FDA 21 CFR 101.9; [25] Canada FDR B.01.401
  - **Publisher / Type:** Peer-reviewed official database paper + Federal regulations
  - **Pub date:** 2022-03 / current 2026 | **Accessed:** 2026-12-01
  - **Confidence:** high | **Class:** regulatory-coverage

## What Could Not Be Found
- An authoritative food-by-food completeness percentage table across all 5,690 CNF items without bulk-scraping 5,690 API calls (not warranted; schema-level absence of Added Sugars and Soluble/Insoluble Fibre is already 100% decisive).
