################################################################################
# Extract all phenotypes from drone imagery
################################################################################
# Workflow:
#   1. install_fieldimager.R   Install packages
#   2. create_fieldmap.Rmd     Fieldbook -> fieldmap
#   3. create_shapefile.Rmd    Plot boundaries
#   4. THIS SCRIPT             One CSV per flight
#   5. plot_data.Rmd           Explore results
#   6. generate_report.Rmd     PDF report
#
# Every step uses the same config file. To make one, copy config/template.R.
#
# To run this step, either
#   RStudio:   set config_file below, set the working directory to the project
#              folder, and click Source
#   Terminal:  Rscript R/extract_all_phenotypes_fieldimager.R config/my_trial.R
################################################################################

config_file <- "config/my_trial.R"

################################################################################

args <- commandArgs(trailingOnly = TRUE)
if (!interactive() && length(args) > 0) config_file <- args[1]
if (!file.exists("R/find_flights.R")) {
  stop("Set the working directory to the project folder (the one containing R/)")
}

suppressPackageStartupMessages({
  library(FIELDimageR)
  library(FIELDimageR.Extra)
  library(terra)
  library(sf)
  library(dplyr)
  library(logging)
})
source("R/config.R")
source("R/find_flights.R")
source("R/extract_functions.R")

# FIELDimageR opens a plot window even with plot = FALSE
if (!interactive()) pdf(NULL)

results <- run_pipeline(config_file)
print(results)
if (!interactive() && any(results$status == "failed")) quit(status = 1)
