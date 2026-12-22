################################################################################
# Phenotype extraction functions
################################################################################
# Shared by every layout. Nothing here depends on whether the imagery came from
# Metashape or Pix4D; see find_flights.R for that.
#
#   RGB ortho -> soil mask (HUE), canopy cover, RGB indices, plant height
#   MS ortho  -> soil mask (NDVI), MS indices, MS plant height (MS_ columns)
#
# Each camera is processed alone. Results are joined by PlotID at the end.
################################################################################

################################################################################
# CONFIGURATION
################################################################################

# Used for any setting the config file leaves out
config_defaults <- list(
  ms_base_dsm_path       = NA,
  n_split                = 0,
  extract_height         = TRUE,
  height_method          = "DSM0",
  height_percentiles     = c(0.1, 0.9),
  rgb_aggregation_factor = 4,
  ms_aggregation_factor  = 2,
  rgb_indices            = c("NGRDI", "BGI", "GLI", "BI", "SI", "VARI"),
  ms_indices             = c("NGRDI", "NDVI", "NDRE", "GNDVI"),
  ms_soil_ndvi_threshold = 0.3,
  overwrite              = FALSE
)

is_unset <- function(x) is.null(x) || length(x) == 0 || is.na(x[1]) || x[1] == ""

#' Read a config file and check its settings
load_config <- function(config_file) {
  if (!file.exists(config_file)) stop("Config file not found: ", config_file)
  env <- new.env()
  sys.source(config_file, envir = env)
  user <- as.list(env)
  cfg <- config_defaults
  cfg[names(user)] <- user   # keeps settings the user set to NULL

  needed <- c("layout", "folder_path", "shapefile_path", "outpath")
  if (cfg$extract_height && cfg$height_method != "Bimodal") {
    needed <- c(needed, "base_dsm_path")
  }
  unset <- needed[vapply(needed, function(n) is_unset(cfg[[n]]), logical(1))]
  if (length(unset) > 0) stop("Not set in config: ", paste(unset, collapse = ", "))

  if (!cfg$layout %in% names(flight_finders)) {
    stop(sprintf("Unknown layout '%s'. Available: %s", cfg$layout,
                 paste(names(flight_finders), collapse = ", ")))
  }
  if (!cfg$height_method %in% c("DSM0", "DTM", "Bimodal")) {
    stop("height_method must be DSM0, DTM or Bimodal")
  }

  # MS cameras have no Blue band; RGB cameras have no NIR or RedEdge
  ind <- read.csv(system.file("extdata", "Indices.txt", package = "FIELDimageR"),
                  sep = "\t")
  check <- function(chosen, allowed, camera) {
    bad <- setdiff(chosen, allowed)
    if (length(bad) > 0) {
      stop(sprintf("Not possible with the %s camera: %s. Allowed: %s", camera,
                   paste(bad, collapse = ", "), paste(allowed, collapse = ", ")))
    }
  }
  check(cfg$rgb_indices, ind$index[ind$band == "C"], "RGB")
  check(cfg$ms_indices, ind$index[!grepl("\\bB\\b", ind$eq)], "MS")
  cfg
}

################################################################################
# SMALL HELPERS
################################################################################

#' Reproject plots to a raster's CRS if they differ
match_crs <- function(plots, raster) {
  target <- sf::st_crs(terra::crs(raster))
  if (sf::st_crs(plots) != target) plots <- sf::st_transform(plots, target)
  plots
}

#' Reduce resolution (a factor of 1 leaves the raster alone)
reduce_resolution <- function(r, factor) {
  if (factor > 1) terra::aggregate(r, fact = factor) else r
}

#' Join two per-plot tables on PlotID, keeping every plot
join_plots <- function(a, b) {
  b <- b[, c("PlotID", setdiff(names(b), names(a))), drop = FALSE]
  merge(a, b, by = "PlotID", all = TRUE)
}

#' Per-plot means of every layer
plot_means <- function(raster, plots) {
  sf::st_drop_geometry(fieldInfo_extra(raster, fieldShape = plots, fun = "mean"))
}

################################################################################
# LOADING IMAGERY
################################################################################

#' Load the bands listed by a finder as one raster
#'
#' Removes no-data pixels: negative values, and Alpha = 0 when there is an alpha
#' layer (listed as "Alpha", or the 2nd layer of a single-band file).
load_bands <- function(bands, factor) {
  read_band <- function(name) {
    b <- bands[bands$band == name, ]
    r <- terra::rast(b$path)
    if (b$layer > terra::nlyr(r)) {
      stop(sprintf("%s has no layer %d (%s)", basename(b$path), b$layer, name))
    }
    out <- terra::clamp(r[[b$layer]], lower = 0, values = FALSE)
    one_file_per_band <- !anyDuplicated(bands$path)
    if (one_file_per_band && terra::nlyr(r) == 2) {
      out <- terra::mask(out, r[[2]] > 0, maskvalues = FALSE)
    }
    reduce_resolution(out, factor)
  }

  names_in <- setdiff(bands$band, "Alpha")
  layers <- lapply(names_in, read_band)
  layers[-1] <- lapply(layers[-1], function(r) {
    if (terra::compareGeom(r, layers[[1]], stopOnError = FALSE)) r
    else terra::resample(r, layers[[1]])
  })
  out <- terra::rast(layers)
  names(out) <- names_in
  if ("Alpha" %in% bands$band) {
    out <- terra::mask(out, read_band("Alpha") > 0, maskvalues = FALSE)
  }
  out
}

#' Stop if the MS bands are on different scales
#'
#' Catches 8-bit bands mixed with 16-bit bands, which gives NDVI near 1 for
#' every plot without any other sign of a problem.
check_band_scales <- function(ms) {
  s <- terra::spatSample(ms, 20000, method = "regular", na.rm = TRUE)
  if (nrow(s) == 0) stop("The multispectral imagery has no valid pixels")
  med <- vapply(s, median, numeric(1))
  if (max(med) > 100 * max(min(med), 1e-6)) {
    stop("MS bands are on different scales, so indices would be wrong. Medians: ",
         paste(names(med), signif(med, 3), sep = " = ", collapse = ", "))
  }
}

################################################################################
# PLANT HEIGHT
################################################################################

#' Height above ground from flight DSM minus ground surface
#'
#' @param soil_mask Mask from fieldMask(); soil pixels are left out
#' @return PlotID, PlantHeight (m), PH.* percentiles, and PlantBiomass
#'   (canopy volume, m3)
height_from_dsm <- function(ground, dsm, plots, soil_mask, percentiles) {
  if (!terra::same.crs(ground, dsm)) ground <- terra::project(ground, dsm)

  height <- fieldMask(fieldHeight(ground, dsm), mask = soil_mask,
                      plot = FALSE)$newMosaic$height

  # The mask step changes the pixel size, so volume is calculated after it.
  # (Masking FIELDimageR's volume layer gives a total that is too small.)
  volume <- height * terra::cellSize(height)

  extract <- function(r, ...) {
    exactextractr::exact_extract(r, plots, progress = FALSE, ...)
  }
  out <- data.frame(PlotID = plots$PlotID, PlantHeight = extract(height, "mean"))
  if (length(percentiles) > 0) {
    out[paste0("PH.", percentiles * 100)] <-
      as.data.frame(extract(height, "quantile", quantiles = percentiles))
  }
  out$PlantBiomass <- extract(volume, "sum")
  out
}

#' Height without a ground surface (experimental)
#'
#' Splits each plot's DSM values into ground and plant at the dip between the
#' first two peaks of their distribution. NA where there are not two peaks.
height_bimodal <- function(dsm, plots, percentiles) {
  rows <- lapply(seq_len(nrow(plots)), function(i) {
    heights <- NA_real_
    v <- terra::values(terra::crop(dsm, terra::ext(plots[i, ])), na.rm = TRUE)[, 1]
    if (length(v) > 10) {
      d <- density(v)
      peaks <- which(diff(sign(diff(d$y))) == -2)
      if (length(peaks) >= 2) {
        dip <- d$x[which.min(d$y[peaks[1]:peaks[2]]) + peaks[1] - 1]
        heights <- v[v > dip] - mean(v[v <= dip])
      }
    }
    out <- data.frame(PlotID = plots$PlotID[i], PlantHeight = mean(heights))
    if (length(percentiles) > 0) {
      out[paste0("PH.", percentiles * 100)] <-
        as.list(quantile(heights, percentiles, na.rm = TRUE))
    }
    out
  })
  out <- dplyr::bind_rows(rows)
  if (anyNA(out$PlantHeight)) {
    logwarn("No height for %d plot(s): no clear ground/plant split",
            sum(is.na(out$PlantHeight)))
  }
  out
}

#' Add plant height columns to a per-plot table, if height is wanted
add_height <- function(result, ortho, base_dsm, plots, soil_mask, cfg, prefix) {
  if (!cfg$extract_height) return(result)
  if (is.na(ortho$dsm_path)) {
    loginfo("No separate DSM for the %s ortho, so no %sPlantHeight",
            ortho$type, prefix)
    return(result)
  }

  loginfo("Extracting plant height (%s)", cfg$height_method)
  dsm <- terra::rast(ortho$dsm_path)[[1]]
  plots <- match_crs(plots, dsm)

  if (cfg$height_method == "Bimodal") {
    height <- height_bimodal(dsm, plots, cfg$height_percentiles)
  } else {
    ground <- base_dsm
    if (cfg$height_method == "DTM") {
      if (is.na(ortho$dtm_path)) {
        logwarn("No DTM for this flight; using the base DSM as ground")
      } else {
        ground <- terra::rast(ortho$dtm_path)[[1]]
      }
    }
    height <- height_from_dsm(ground, dsm, plots, soil_mask, cfg$height_percentiles)
  }
  names(height)[-1] <- paste0(prefix, names(height)[-1])
  join_plots(result, height)
}

################################################################################
# PROCESSING ONE ORTHO
################################################################################

#' RGB ortho: canopy cover, RGB indices, plant height
process_rgb <- function(ortho, base_dsm, plots, cfg) {
  rgb <- load_bands(ortho$bands[[1]], cfg$rgb_aggregation_factor)
  plots <- match_crs(plots, rgb)
  soil_removed <- fieldMask(rgb, Red = 1, Green = 2, Blue = 3,
                            index = "HUE", plot = FALSE)

  loginfo("Extracting canopy cover and RGB indices")
  indices <- fieldIndex(soil_removed$newMosaic, Red = 1, Green = 2, Blue = 3,
                        index = cfg$rgb_indices, plot = FALSE)
  canopy <- fieldArea(soil_removed$newMosaic, fieldShape = plots)

  result <- join_plots(plot_means(indices, plots),
                       as.data.frame(canopy)[, c("PlotID", "AreaPercentage")])
  add_height(result, ortho, base_dsm, plots, soil_removed$mask, cfg, prefix = "")
}

#' MS ortho: band means, MS indices, MS plant height (all MS_ columns)
process_ms <- function(ortho, ms_base_dsm, plots, cfg) {
  ms <- load_bands(ortho$bands[[1]], cfg$ms_aggregation_factor)
  check_band_scales(ms)
  plots <- match_crs(plots, ms)

  # FIELDimageR insists on a Blue band, so give it an empty one. load_config()
  # has already refused any index that would use it.
  blue <- terra::init(ms[["Red"]], NA)
  names(blue) <- "Blue"
  ms <- c(ms[[c("Red", "Green")]], blue, ms[[c("NIR", "RedEdge")]])

  soil_removed <- fieldMask(ms, Red = 1, Green = 2, Blue = 3, NIR = 4, RedEdge = 5,
                            index = "NDVI", cropValue = cfg$ms_soil_ndvi_threshold,
                            cropAbove = FALSE, plot = FALSE)

  loginfo("Extracting multispectral indices")
  indices <- fieldIndex(soil_removed$newMosaic, Red = 1, Green = 2, Blue = 3,
                        NIR = 4, RedEdge = 5, index = cfg$ms_indices, plot = FALSE)
  indices <- indices[[names(indices) != "Blue"]]
  names(indices) <- paste0("MS_", names(indices))

  add_height(plot_means(indices, plots), ortho, ms_base_dsm, plots,
             soil_removed$mask, cfg, prefix = "MS_")
}

################################################################################
# SPLIT ROWS
################################################################################

#' Change shapefile column numbers back to fieldbook column numbers
#'
#' Reverses the shift that create_fieldmap.Rmd adds for split rows.
correct_split_row_columns <- function(data, n_split) {
  col <- which(tolower(names(data)) == "column")
  if (n_split <= 0) return(data)
  if (length(col) != 1) {
    logwarn("n_split is set but the shapefile has no 'column' field; not corrected")
    return(data)
  }
  x <- as.numeric(data[[col]])
  between <- (max(x, na.rm = TRUE) - 2 * n_split) / (n_split + 1)
  data[[col]] <- x - 2 * floor((x - 1) / (between + 2))
  data
}

################################################################################
# RUNNING EVERYTHING
################################################################################

#' Load the plots and bare-ground surfaces used for every flight
load_shared_data <- function(cfg) {
  if (!file.exists(cfg$shapefile_path)) {
    stop("Shapefile not found: ", cfg$shapefile_path)
  }
  plots <- sf::st_read(cfg$shapefile_path, quiet = TRUE)
  if (!"PlotID" %in% names(plots)) stop("The shapefile needs a PlotID field")
  if (anyNA(plots$PlotID) || anyDuplicated(plots$PlotID)) {
    stop("PlotID in the shapefile must be unique, with no blanks")
  }
  loginfo("Loaded %d plots", nrow(plots))

  load_dsm <- function(path) {
    if (is_unset(path)) return(NULL)
    if (!file.exists(path)) stop("Base DSM not found: ", path)
    terra::rast(path)[[1]]
  }
  use_base <- cfg$extract_height && cfg$height_method != "Bimodal"
  base <- if (use_base) load_dsm(cfg$base_dsm_path)
  ms_base <- if (use_base) load_dsm(cfg$ms_base_dsm_path)
  list(plots = plots, base_dsm = base, ms_base_dsm = ms_base)
}

#' Process every ortho for one flight and write one CSV
#' @return "written", "skipped" or "failed"
process_flight <- function(orthos, shared, cfg) {
  flight <- orthos$flight_name[1]
  output_csv <- file.path(cfg$outpath, paste0(flight, ".csv"))
  if (file.exists(output_csv) && !cfg$overwrite) {
    loginfo("Output already exists, skipping: %s", basename(output_csv))
    return("skipped")
  }

  tryCatch({
    results <- lapply(seq_len(nrow(orthos)), function(i) {
      ortho <- orthos[i, ]
      loginfo("Processing %s ortho", ortho$type)
      if (ortho$type == "RGB") {
        process_rgb(ortho, shared$base_dsm, shared$plots, cfg)
      } else {
        ms_base <- shared$ms_base_dsm
        if (is.null(ms_base)) ms_base <- shared$base_dsm
        process_ms(ortho, ms_base, shared$plots, cfg)
      }
    })
    combined <- Reduce(join_plots, results)
    combined <- correct_split_row_columns(combined, cfg$n_split)
    write.csv(combined, output_csv, row.names = FALSE)
    loginfo("Wrote %s", basename(output_csv))
    "written"
  }, error = function(e) {
    # Nothing is written, so the flight is tried again on the next run
    logerror("Error processing %s: %s", flight, conditionMessage(e))
    "failed"
  })
}

#' Process all flights described by a config file
#' @return Table of flight_name and status (invisibly)
run_pipeline <- function(config_file) {
  cfg <- load_config(config_file)
  dir.create(cfg$outpath, recursive = TRUE, showWarnings = FALSE)
  if (!dir.exists(cfg$outpath)) stop("Cannot create output folder: ", cfg$outpath)

  logReset()
  basicConfig()
  addHandler(writeToFile, file = file.path(cfg$outpath, "processing.log"),
             level = "DEBUG")
  loginfo("=== %s (layout: %s) ===", basename(config_file), cfg$layout)

  shared  <- load_shared_data(cfg)
  flights <- flight_finders[[cfg$layout]](cfg$folder_path)
  if (nrow(flights) == 0) {
    logwarn("No orthos found in %s. Is `layout` right?", cfg$folder_path)
    return(invisible(data.frame(flight_name = character(), status = character())))
  }
  loginfo("Found %d RGB and %d MS ortho(s)",
          sum(flights$type == "RGB"), sum(flights$type == "MS"))

  if (is.null(shared$ms_base_dsm) && !is.null(shared$base_dsm) &&
      any(flights$type == "MS" & !is.na(flights$dsm_path))) {
    logwarn(paste("ms_base_dsm_path is not set, so MS height uses base_dsm_path.",
                  "This is only right if both have the same vertical reference."))
  }

  names_all <- unique(flights$flight_name)
  status <- vapply(seq_along(names_all), function(i) {
    loginfo("--- Flight %d/%d: %s ---", i, length(names_all), names_all[i])
    process_flight(flights[flights$flight_name == names_all[i], ], shared, cfg)
  }, character(1))

  loginfo("=== Done: %d written, %d skipped, %d failed ===", sum(status == "written"),
          sum(status == "skipped"), sum(status == "failed"))
  loginfo("Output folder: %s", cfg$outpath)
  invisible(data.frame(flight_name = names_all, status = status))
}
