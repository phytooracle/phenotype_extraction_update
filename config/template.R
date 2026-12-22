################################################################################
# Settings for one trial. Copy this file, rename it, and fill it in.
# Copies stay on your computer: git ignores everything in config/ but this file.
################################################################################

### WHERE THINGS ARE ###
# How the flight folders are organized: "metashape", "pix4d" or "flat".
# See R/find_flights.R for the files each one expects, or to add another.
layout <- "metashape"

folder_path    <- "path/to/folder/containing/the/flight/folders"
shapefile_path <- "path/to/plots.shp"      # needs a unique PlotID field
outpath        <- "outputs/2025/My_Trial"  # one CSV per flight, plus a log

# Bare-ground DSM/DEM from before the crop emerged
base_dsm_path <- "path/to/bare_ground_dsm.tif"

# Bare-ground DEM from the MS camera, for MS_PlantHeight (Metashape only).
# NA uses base_dsm_path, which needs the same vertical reference.
ms_base_dsm_path <- NA

### OPTIONS ###
n_split   <- 0      # number of split row sets, as in create_fieldmap.Rmd
overwrite <- FALSE  # TRUE replaces CSVs that already exist in outpath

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

### INDICES ###
rgb_indices <- c("NGRDI", "BGI", "GLI", "BI", "SI", "VARI")
# The MS camera has no Blue band, so indices that use Blue are not possible
ms_indices  <- c("NGRDI", "NDVI", "NDRE", "GNDVI")

# MS pixels with NDVI below this count as soil
ms_soil_ndvi_threshold <- 0.3
