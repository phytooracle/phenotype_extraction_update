################################################################################
# EXAMPLE: 2024 maize, using the fieldbook and shapefile in this repository
################################################################################
# Shows a filled-in config. Anything not set here uses the value in template.R.
#
# create_fieldmap.Rmd runs as is. The other steps also need the drone imagery,
# which is not in the repository; put it in 2024_maize_orthos/ laid out like this:
#   2024_maize_orthos/rgb/{flight}_transparent_mosaic_group1.tif
#   2024_maize_orthos/dsm/{flight}_dsm_adjusted.tif
################################################################################

### FILES ###
fieldbook_path <- "fieldmaps/2024_Maize_Fieldbook.csv"

# This trial's shapefile was already made and then adjusted, so use that one.
# create_shapefile.Rmd will not replace it.
shapefile_path <- "shapefile/2024_maize_updated.shp"

# Not set, so they are named after this file:
#   fieldmaps/example_2024_maize_Fieldmap.csv
#   outputs/example_2024_maize/
#   figures/example_2024_maize_drone_metrics.pdf

### FIELDMAP ###
# 24 planted rows with 2 empty rows in the middle
n_split <- 1

### SHAPEFILE ###
# Plot 101 is in the bottom-right corner of the ortho
shapefile_ortho_path <- "2024_maize_orthos/rgb/3_18_2024_Field8_Maize_P4_15m_RGB_transparent_mosaic_group1.tif"
starting_corner      <- "bottom-right"
field_orientation    <- "horizontal"

### EXTRACTION ###
# RGB flights only, in one rgb/ and one dsm/ folder
layout        <- "flat"
folder_path   <- "2024_maize_orthos"
base_dsm_path <- "2024_maize_orthos/dsm/3_18_2024_Field8_Maize_P4_15m_RGB_dsm_offset.tif"

### PLOTS AND REPORT ###
genotype_col <- "Accession"
