################################################################################
# Settings for one trial, used by every step
################################################################################
# 1. Copy this file and name it after the trial, e.g. config/sorghum_2025.R
# 2. Fill it in. You can leave out any setting that is fine as it is here.
# 3. Set config_file to its name at the top of each step.
#
# config/example_2024_maize.R is a filled-in example. Your copies stay on your
# computer: git ignores everything in config/ except the template and example.
#
# Relative paths start from the project folder. On Windows use / not \.
################################################################################

### FILES ###
# Fieldbook with plot, range and column, plus genotype, treatment, etc.
fieldbook_path <- "path/to/fieldbook.csv"

# Files the steps create. NULL names them after this config file, and each step
# finds the one before it. Set a path to use a file you already have.
fieldmap_path  <- NULL   # fieldmaps/{config name}_Fieldmap.csv
shapefile_path <- NULL   # shapefile/{config name}.shp (needs a PlotID field)
outpath        <- NULL   # outputs/{config name}/, one CSV per flight
report_pdf     <- NULL   # figures/{config name}_drone_metrics.pdf

### FIELDMAP ###
# Number of split row SETS (0 if none). 2 empty rows after every 12 planted rows
# in a 24-row field is 1 set; in a 36-row field it is 2 sets.
n_split <- 0

### SHAPEFILE ###
# RGB ortho to draw the plots on. Pick a flight where the rows are easy to see.
shapefile_ortho_path <- "path/to/orthomosaic.tif"

# Preview resolution reduction (higher = faster; 8 for large images)
shapefile_aggregation_factor <- 8

# Corner with the lowest range and column, looking at the ortho with north up:
# "top-left", "top-right", "bottom-left" or "bottom-right"
starting_corner <- "top-left"

# "horizontal" if rows run left-right in the image, "vertical" if top-bottom
field_orientation <- "horizontal"

### EXTRACTION ###
# How the flight folders are organized: "metashape", "pix4d" or "flat".
# See R/find_flights.R for the files each one expects, or to add another.
layout      <- "metashape"
folder_path <- "path/to/folder/containing/the/flight/folders"

# Bare-ground DSM/DEM from before the crop emerged
base_dsm_path <- "path/to/bare_ground_dsm.tif"

# Bare-ground DEM from the MS camera, for MS_PlantHeight (Metashape only).
# NA uses base_dsm_path, which needs the same vertical reference.
ms_base_dsm_path <- NA

overwrite <- FALSE  # TRUE redoes flights that already have a CSV in outpath

extract_height     <- TRUE
height_percentiles <- c(0.1, 0.9)  # NULL for none

# Ground surface for plant height:
#   "DSM0"     base_dsm_path (recommended)
#   "DTM"      each flight's own DTM (Pix4D), or base_dsm_path if missing
#   "Bimodal"  estimated within each plot; no ground DSM needed (experimental)
height_method <- "DSM0"

# Resolution reduction (higher = faster, less detail)
rgb_aggregation_factor <- 4
ms_aggregation_factor  <- 2

rgb_indices <- c("NGRDI", "BGI", "GLI", "BI", "SI", "VARI")
# The MS camera has no Blue band, so indices that use Blue are not possible
ms_indices  <- c("NGRDI", "NDVI", "NDRE", "GNDVI")

# MS pixels with NDVI below this count as soil
ms_soil_ndvi_threshold <- 0.3

### PLOTS AND REPORT ###
# Fieldbook column names
plot_col     <- "plot"       # e.g. "subplot"
genotype_col <- "genotype"   # e.g. "accession" or "entry"

# Which plots to use, e.g. filter_col <- "type" and
# filter_val <- c("experimental", "check"). NULL uses every plot.
filter_col <- NULL
filter_val <- NULL

# Trend curve grouping. NULL color_col uses genotype; NULL linetype_col skips it.
color_col    <- NULL
linetype_col <- NULL

# Phenotype shown in the field heatmap
heatmap_var <- "plant_height"

# Dates to leave out, e.g. c("06_30_2025")
exclude_dates <- NULL

# Drop rows with 90th percentile height at or above this many meters
max_ph_90 <- NULL

# Divide columns by a number on some dates, for flights exported on another scale:
# list(dates = c("06_13_2025"), divide = c(red_mean = 100, nir_mean = 32768))
rescale <- NULL

# Report page size (inches)
pdf_width  <- 14
pdf_height <- 8.5
