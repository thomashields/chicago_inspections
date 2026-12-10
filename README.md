# Chicago Food Inspections: Exploratory Data Analysis

Final project for an exploratory data analysis course (Fall 2026, South Dakota State University).

**Question:** what makes a food establishment fail its inspection, and does it depend on the reason for
the inspection?

The data is the City of Chicago's food inspection records (Chicago Department of Public Health), from
July 2018 to November 2026. One row is one inspection. License inspections are excluded, so the results
describe businesses that are already open.

## Files

| File | What it is |
|---|---|
| `chicago_inspections_eda_Thomas_Shields.qmd` | The report (Quarto). Tabs: Background, Data Cleaning, Violation Numbers, Map, Analysis, Re-inspections, Main Results |
| `data_cleaning.R` | All data cleaning. The report runs it with `source()` |
| `foodinspections_description.pdf` | Official data dictionary. Its date range and violation numbers are out of date (the data uses Chicago's 2018 food code, violations 1–64) |
| `EDA_final_project_outline_Thomas_Shields.docx` | Project outline |
| `chicago_inspections.Rproj` | RStudio project |

Not in the repository (see `.gitignore`):

- `chicago_food_inspections.csv`: the raw data (about 160 MB, over GitHub's file size limit).
- `chicago_inspections_clean.rds`, `chicago_violations_long.rds`: cleaned data, created by `data_cleaning.R`.
- The rendered report (`.html` and `_files/` folder), created by rendering the `.qmd`.

## How to run it

1. Download the **Food Inspections** data set from the City of Chicago Data Portal
   ([data.cityofchicago.org](https://data.cityofchicago.org)) as CSV. Save it in this folder as
   `chicago_food_inspections.csv`.
2. Install R and Quarto, then the R packages:

   ```r
   install.packages(c("tidyverse", "janitor", "knitr", "leaflet", "htmltools",
                      "htmlwidgets", "plotly", "scales"))
   ```

3. Render the report from this folder:

   ```
   quarto render chicago_inspections_eda_Thomas_Shields.qmd
   ```

   Rendering takes a few minutes, mostly for the 100-pick robustness checks. The HTML is about 20 MB
   because of the interactive map.

A newer download includes more recent inspections, so the numbers will differ slightly. All numbers in the
report are computed when it renders.

## Method in brief

- **Cleaning:** keep Chicago only, fix spelling variants by exact match, drop invalid risk levels and
  duplicate reports, remove license inspections, and split the violations text into one row per violation.
- **Sample:** one randomly chosen inspection per business (re-inspections excluded), so each business
  counts once. Repeated with 100 other random picks to check the results don't depend on the pick.
- **Analysis:** chi-square test for inspection reason vs. fail; violation counts and fail rates by
  violation. Re-inspections are analyzed as a separate paired sample (first fail and the re-inspection
  that followed).
- **Results** are descriptive associations, not causal effects.
