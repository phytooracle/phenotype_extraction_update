################################################################################
# Flight finders: where the files are for each processing software
################################################################################
# This is the ONLY file that knows about folder layouts and file names.
#
# TO ADD A NEW LAYOUT
#   1. Copy one of the find_flights_*() functions below and change the paths.
#   2. Add it to `flight_finders` at the bottom of this file.
#   3. Set `layout <- "your_name"` in your config file.
#
# Every finder takes the folder that holds the flights and returns a table with
# ONE ROW PER ORTHO, built with rgb_row() and ms_row(). A flight with both
# cameras has two rows with the same flight_name. The RGB and multispectral
# (MS) cameras must never be combined in one row.
################################################################################

# Flight folders start with a date: MM_DD_YYYY_...
flight_pattern <- "^\\d{1,2}_\\d{1,2}_\\d{4}_"

################################################################################
# HELPERS
################################################################################

#' The path if the file exists, otherwise NA
if_exists <- function(path) if (file.exists(path)) path else NA_character_

#' Find one file in a folder by pattern. NA if none; error if more than one.
find_one <- function(folder, pattern) {
  files <- list.files(folder, pattern = pattern, full.names = TRUE,
                      ignore.case = TRUE)
  if (length(files) > 1) {
    stop(sprintf("More than one file matches '%s' in %s: %s", pattern, folder,
                 paste(basename(files), collapse = ", ")))
  }
  if (length(files) == 0) NA_character_ else files
}

#' List the flight folders inside a folder
list_flight_dirs <- function(folder_path) {
  if (!dir.exists(folder_path)) stop("Flight folder not found: ", folder_path)
  dirs <- list.dirs(folder_path, recursive = FALSE, full.names = TRUE)
  is_flight <- grepl(flight_pattern, basename(dirs))
  if (any(!is_flight)) {
    loginfo("Ignoring %d non-flight folder(s): %s", sum(!is_flight),
            paste(basename(dirs[!is_flight]), collapse = ", "))
  }
  dirs[is_flight]
}

#' Table row for an RGB ortho (layers 1-3 = Red, Green, Blue)
#' @param dsm_path DSM/DEM for plant height, or NA
#' @param dtm_path Per-flight terrain model (only for height_method "DTM"), or NA
rgb_row <- function(flight_name, ortho_path, dsm_path = NA, dtm_path = NA) {
  row <- data.frame(flight_name = flight_name, type = "RGB",
                    dsm_path = as.character(dsm_path),
                    dtm_path = as.character(dtm_path))
  row$bands <- list(data.frame(band = c("Red", "Green", "Blue"),
                               path = ortho_path, layer = 1:3))
  row
}

#' Table row for multispectral imagery
#' @param paths One path (all bands in one file) or one path per band
#' @param layers Named layer numbers. Needs Red, Green, RedEdge and NIR;
#'   Alpha is optional. In the same order as `paths` when there are several.
ms_row <- function(flight_name, paths, layers, dsm_path = NA, dtm_path = NA) {
  row <- data.frame(flight_name = flight_name, type = "MS",
                    dsm_path = as.character(dsm_path),
                    dtm_path = as.character(dtm_path))
  row$bands <- list(data.frame(band = names(layers), path = unname(paths),
                               layer = unname(layers)))
  row
}

################################################################################
# METASHAPE
################################################################################
# {flight}/{flight}_ortho-RGB.tif   {flight}/{flight}_DEM-RGB.tif
# {flight}/{flight}_ortho-MS.tif    {flight}/{flight}_DEM-MS.tif

find_flights_metashape <- function(folder_path) {
  rows <- lapply(list_flight_dirs(folder_path), function(dir) {
    flight <- basename(dir)
    file_for <- function(suffix) if_exists(file.path(dir, paste0(flight, suffix)))

    rgb <- file_for("_ortho-RGB.tif")
    ms  <- file_for("_ortho-MS.tif")
    if (is.na(rgb) && is.na(ms)) logwarn("No ortho found in %s", dir)

    dplyr::bind_rows(
      if (!is.na(rgb)) rgb_row(flight, rgb, file_for("_DEM-RGB.tif")),
      if (!is.na(ms))  ms_row(flight, ms,
                              c(Green = 1, Red = 2, RedEdge = 3, NIR = 4, Alpha = 5),
                              file_for("_DEM-MS.tif"))
    )
  })
  dplyr::bind_rows(rows)
}

################################################################################
# PIX4D
################################################################################
# {flight}/3_dsm_ortho/2_mosaic/*_transparent_mosaic_group1.tif   RGB camera
# {flight}/3_dsm_ortho/1_dsm/{flight}_dsm.tif  (and _dtm.tif)
# {flight}/4_index/reflectance/*_reflectance_{red,green,red edge,nir}.tif
#
# Only the MS camera's own reflectance files are used for MS indices. Do not use:
#   *_group1.tif           RGB camera, not the MS camera
#   *_merged_5band.tif     old merge of both cameras
#   *_transparent_mosaic_* not reflectance; bands are on different scales
#
# Pix4D makes one DSM per project, so height is reported once (RGB row).

find_flights_pix4d <- function(folder_path) {
  rows <- lapply(list_flight_dirs(folder_path), function(dir) {
    flight  <- basename(dir)
    dsm_dir <- file.path(dir, "3_dsm_ortho", "1_dsm")
    ms_dir  <- file.path(dir, "4_index", "reflectance")

    rgb <- find_one(file.path(dir, "3_dsm_ortho", "2_mosaic"),
                    "_transparent_mosaic_group1\\.tif$")
    ms  <- c(Red     = find_one(ms_dir, "_reflectance_red\\.tif$"),
             Green   = find_one(ms_dir, "_reflectance_green\\.tif$"),
             RedEdge = find_one(ms_dir, "_reflectance_red[ _]?edge\\.tif$"),
             NIR     = find_one(ms_dir, "_reflectance_nir\\.tif$"))

    if (is.na(rgb)) {
      logwarn("%s: no RGB mosaic found, so no RGB indices, cover or height", flight)
    }
    if (anyNA(ms) && (dir.exists(ms_dir) || grepl("MS", flight))) {
      logwarn("%s: skipping MS, missing reflectance file(s): %s", flight,
              paste(names(ms)[is.na(ms)], collapse = ", "))
    }

    dplyr::bind_rows(
      if (!is.na(rgb)) rgb_row(flight, rgb,
                               if_exists(file.path(dsm_dir, paste0(flight, "_dsm.tif"))),
                               if_exists(file.path(dsm_dir, paste0(flight, "_dtm.tif")))),
      if (!anyNA(ms)) ms_row(flight, ms, c(Red = 1, Green = 1, RedEdge = 1, NIR = 1))
    )
  })
  dplyr::bind_rows(rows)
}

################################################################################
# FLAT FOLDERS (RGB only; the layout of the 2024 maize example)
################################################################################
# rgb/{flight}_transparent_mosaic_group1.tif
# dsm/{flight}_dsm*.tif     e.g. _dsm.tif, _dsm_adjusted.tif, _dsm_offset.tif

find_flights_flat <- function(folder_path) {
  suffix <- "_transparent_mosaic_group1\\.tif$"
  orthos <- list.files(file.path(folder_path, "rgb"), pattern = suffix,
                       full.names = TRUE)
  rows <- lapply(orthos, function(path) {
    flight <- sub(suffix, "", basename(path))
    rgb_row(flight, path,
            find_one(file.path(folder_path, "dsm"),
                     paste0("^", flight, "_dsm.*\\.tif$")))
  })
  dplyr::bind_rows(rows)
}

################################################################################
# AVAILABLE LAYOUTS (names to use for `layout` in the config file)
################################################################################

flight_finders <- list(
  metashape = find_flights_metashape,
  pix4d     = find_flights_pix4d,
  flat      = find_flights_flat
)
