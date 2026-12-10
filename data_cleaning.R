# data_cleaning.R
# Cleans the raw Chicago food inspections data.
# Outputs:
#   inspections      - cleaned data, one row per inspection
#   violations_long  - one row per violation (links to inspections by inspection_id)
#   violation_codes  - lookup: violation number -> reason
#   facility_lookup  - lookup: original facility_type -> facility_type_clean
#   cleaning_log     - rows remaining after each step
# License inspections are removed (Step 10).
# Saved to chicago_inspections_clean.rds and chicago_violations_long.rds.
# Every step is described in chicago_inspections_eda_Thomas_Shields.qmd.

library(tidyverse)
library(janitor)

# ---- Step 1: Load data and standardize column names ----------------------
# clean_names() turns "License #" -> license_number, "Inspection Date" -> inspection_date, etc.
raw <- read_csv("chicago_food_inspections.csv", show_col_types = FALSE) |>
  clean_names()

cleaning_log <- tibble(step = "1. Load raw data, clean column names", rows = nrow(raw))

# ---- Step 2: Fix misspellings of "Chicago" -------------------------------
# All of these are typos/variants of Chicago found in the city column.
chicago_variants <- c("CHICAGO", "Chicago", "chicago", "CHicago", "CCHICAGO",
                      "CHICAGOO", "CHICAGO.", "CHICAGOC", "CHICAGOCHICAGO",
                      "312CHICAGO", "CH")

# Keep a record of what was recoded (for the qmd)
city_variants_fixed <- raw |>
  filter(city %in% chicago_variants, city != "CHICAGO") |>
  count(city, sort = TRUE, name = "inspections")

inspections <- raw |>
  mutate(city = if_else(city %in% chicago_variants, "CHICAGO", city))

cleaning_log <- add_row(cleaning_log, step = "2. Recode misspellings of Chicago",
                        rows = nrow(inspections))

# ---- Step 3: Remove establishments outside Chicago or with no city -------
# Suburbs (Evanston, Oak Park, ...) and other states (Los Angeles, New York, ...).
# Rows with a missing city are also removed. We do NOT fill them in from ZIP code,
# because ZIP codes can cross city boundaries.
n_city_na <- sum(is.na(inspections$city))

removed_cities <- inspections |>
  filter(is.na(city) | city != "CHICAGO") |>
  count(city, state, sort = TRUE, name = "inspections")

inspections <- inspections |>
  filter(city == "CHICAGO")

cleaning_log <- add_row(cleaning_log, step = "3. Remove inspections outside Chicago or with no city",
                        rows = nrow(inspections))

# NOTE: Non-outcome results (Out of Business, No Entry, Not Ready,
# Business Not Located) are intentionally KEPT for now.

# ---- Step 4: Clean risk --------------------------------------------------
# Official categories are Risk 1 (High), Risk 2 (Medium), Risk 3 (Low).
# Remove "All" (not an official category) and missing risk.
# Store risk as an ordered factor so High < Medium < Low order is kept in tables/plots.
removed_risk <- inspections |>
  filter(is.na(risk) | risk == "All") |>
  count(risk, name = "inspections")

inspections <- inspections |>
  filter(risk %in% c("Risk 1 (High)", "Risk 2 (Medium)", "Risk 3 (Low)")) |>
  mutate(risk = factor(risk,
                       levels = c("Risk 1 (High)", "Risk 2 (Medium)", "Risk 3 (Low)"),
                       ordered = TRUE))

cleaning_log <- add_row(cleaning_log, step = "4. Remove risk 'All' and missing risk",
                        rows = nrow(inspections))

# ---- Step 5: Remove duplicate inspection reports -------------------------
# Rows that are identical in EVERY column except inspection_id are the same
# inspection entered twice. Keep the first copy.
# (Done before splitting violations so duplicates don't double-count violations.)
n_before_dups <- nrow(inspections)

inspections <- inspections |>
  distinct(across(-inspection_id), .keep_all = TRUE)

n_duplicates <- n_before_dups - nrow(inspections)

cleaning_log <- add_row(cleaning_log, step = "5. Remove duplicate inspection reports",
                        rows = nrow(inspections))

# ---- Step 6: License number 0 -> missing ---------------------------------
# license_number 0 is used for places with no city business license (mostly
# churches, religious schools, nonprofits, special events). These are real
# inspections, so we KEEP the rows, but set 0 to NA so the ~125 different
# places aren't treated as one establishment when counting by license.
n_license_zero <- sum(inspections$license_number == 0, na.rm = TRUE)

inspections <- inspections |>
  mutate(license_number = na_if(license_number, 0))

# ---- Step 7: Parse inspection date ---------------------------------------
# inspection_date is read in as text ("07/03/2018"); convert to a real Date
# and add year and month columns for time analysis.
inspections <- inspections |>
  mutate(inspection_date = mdy(inspection_date),
         year  = year(inspection_date),
         month = month(inspection_date, label = TRUE))

# ---- Step 8: Clean facility types (exact matches only) --------------------
# facility_type is free text with ~300 different values. We do NOT guess groups
# from keywords. Instead, facility_type_clean is built from EXACT matches:
#   a) Capitalization and extra spaces are standardized ("TAVERN" = "tavern").
#   b) Clear misspellings / spelling variants of the SAME name are fixed
#      (listed one by one in `facility_typos` below).
#   c) Combined grocery + restaurant types get their own category, "Grocery / Restaurant".
#   d) Types with at least 100 inspections keep their own name. Everything rarer
#      becomes "Other"; missing becomes "Unknown".
# The original facility_type column is kept unchanged.
# For analyses, filter on specific values of facility_type_clean (e.g. "Restaurant").

# (b) Misspellings/variants -> the name they are a variant of (all in capitals)
facility_typos <- c(
  "CHILDRENS SERVICES FACILITY"       = "CHILDREN'S SERVICES FACILITY",
  "1023 CHILDERN'S SERVICES FACILITY" = "CHILDREN'S SERVICES FACILITY", # 1023 = license code
  "1023-CHILDREN'S SERVICES FACILITY" = "CHILDREN'S SERVICES FACILITY",
  "1023 CHILDREN'S SERVICES FACILITY" = "CHILDREN'S SERVICES FACILITY",
  "PUBLIC SHCOOL"                     = "PUBLIC SCHOOL",
  "CONVENIENT STORE"                  = "CONVENIENCE STORE",
  "CONVNIENCE STORE"                  = "CONVENIENCE STORE",
  "COMMISARY"                         = "COMMISSARY",
  "COMMIASARY"                        = "COMMISSARY",
  "MOBILPREPARED FOOD VENDOR"         = "MOBILE PREPARED FOOD VENDOR",
  "ROOFTOPS"                          = "ROOFTOP",
  "ROOF TOPS"                         = "ROOFTOP",
  "ROOF TOP"                          = "ROOFTOP",
  "WRIGLEY ROOFTOP"                   = "ROOFTOP",
  "THEATRE"                           = "THEATER",
  "MOVIE THEATRE"                     = "MOVIE THEATER",
  "HERBAL LIFE"                       = "HERBALIFE",
  "HERABALIFE"                        = "HERBALIFE",
  "EVENT VENU"                        = "EVENT VENUE"
)

# (c) Combined grocery + restaurant types
grocery_restaurant <- c("GROCERY/RESTAURANT", "GROCERY & RESTAURANT",
                        "RESTAURANT/GROCERY STORE", "GROCERY STORE/RESTAURANT")

min_inspections <- 100   # (d) threshold for keeping a type's own name

inspections <- inspections |>
  mutate(
    ft = str_squish(str_to_upper(facility_type)),                          # (a)
    ft = if_else(ft %in% names(facility_typos), facility_typos[ft], ft),  # (b)
    ft = if_else(ft %in% grocery_restaurant, "GROCERY / RESTAURANT", ft)  # (c)
  ) |>
  add_count(ft, name = "ft_n") |>
  mutate(facility_type_clean = case_when(                                  # (d)
    is.na(ft)                                          ~ "Unknown",
    ft == "GROCERY / RESTAURANT" | ft_n >= min_inspections ~ str_to_title(ft),
    TRUE                                               ~ "Other"
  )) |>
  select(-ft, -ft_n)

# Lookup table: every original value and the clean type it became (for the qmd)
facility_lookup <- inspections |>
  count(facility_type_clean, facility_type, name = "inspections") |>
  arrange(facility_type_clean, desc(inspections))

# ---- Step 9: Split the violations column ---------------------------------
# The raw `violations` column packs every violation for an inspection into one
# long string, separated by " | ". Each violation looks like:
#   "55. PHYSICAL FACILITIES INSTALLED, MAINTAINED & CLEAN - Comments: <inspector notes>"
# We split this into a separate table with ONE ROW PER VIOLATION:
#   inspection_id      -> links back to `inspections`
#   violation_num      -> the number before the period (1-64)
#   violation_reason   -> the official violation title
#   violation_comments -> the inspector's notes (NA if none were written)
violations_long <- inspections |>
  filter(!is.na(violations)) |>
  select(inspection_id, violations) |>
  separate_longer_delim(violations, delim = " | ") |>
  mutate(
    violation_num      = as.integer(str_extract(violations, "^\\d+")),
    violation_reason   = violations |>
      str_remove("^\\d+\\.\\s*") |>
      str_remove("\\s*- Comments:.*$") |>
      str_trim(),
    violation_comments = str_trim(str_extract(violations, "(?<=- Comments:).*$"))
  ) |>
  select(-violations)

# Lookup table: each violation number and its reason (one row per number)
violation_codes <- violations_long |>
  distinct(violation_num, violation_reason) |>
  arrange(violation_num)

# Number of DISTINCT violation numbers per inspection. (An inspector sometimes
# lists the same number more than once with different comments; those count once.)
# Inspections with no violations listed get 0.
violation_counts <- violations_long |>
  distinct(inspection_id, violation_num) |>
  count(inspection_id, name = "n_violations")

inspections <- inspections |>
  left_join(violation_counts, by = "inspection_id") |>
  mutate(n_violations = replace_na(n_violations, 0L))

cleaning_log <- add_row(cleaning_log,
                        step = "6-9. License 0 -> NA, parse dates, clean facility types, split violations",
                        rows = nrow(inspections))

# ---- Step 10: Remove license inspections ----------------------------------
# License inspections ("License" and "License Re-Inspection") happen BEFORE a
# business opens, as a requirement for getting its license. They follow different
# rules: a business can fail for reasons outside the numbered violation list
# (most failed inspections with no violations listed are license inspections).
# They are removed from everything (map, analysis, re-inspections).
license_types <- c("License", "License Re-Inspection")
n_license_insp <- sum(inspections$inspection_type %in% license_types)

inspections <- inspections |>
  filter(!inspection_type %in% license_types)
violations_long <- violations_long |>
  filter(inspection_id %in% inspections$inspection_id)

cleaning_log <- add_row(cleaning_log, step = "10. Remove license inspections",
                        rows = nrow(inspections))

# ---- Save ----------------------------------------------------------------
saveRDS(inspections, "chicago_inspections_clean.rds")
saveRDS(violations_long, "chicago_violations_long.rds")
print(cleaning_log)
