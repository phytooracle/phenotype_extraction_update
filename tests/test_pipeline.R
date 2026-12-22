################################################################################
# Tests on small made-up fields where the right answers are known
# Run from the project folder: Rscript tests/test_pipeline.R
################################################################################
suppressPackageStartupMessages({
  library(FIELDimageR); library(FIELDimageR.Extra); library(terra)
  library(sf); library(dplyr); library(logging); library(testthat)
})
source("R/config.R"); source("R/find_flights.R"); source("R/extract_functions.R")
pdf(NULL)

root <- file.path(tempfile("pheno")); dir.create(root)
flight <- "6_3_2025_Test_M3E_15m_RGB_MS"
field <- ext(409000, 409016, 3660000, 3660008)
utm <- "EPSG:32612"

# Four 4 x 8 m plots. The west half of each plot is crop, the east half soil.
grid <- st_make_grid(st_bbox(c(xmin = 409000, xmax = 409016, ymin = 3660000,
                               ymax = 3660008), crs = 32612), n = c(4, 1))
plots <- st_sf(PlotID = c("0101", "0102", "0103", "0104"), ID = 1:4,
               plot = 101:104, range = 1, column = 1:4, geometry = grid)
shp <- file.path(root, "plots.shp")
st_write(st_transform(plots, 4326), shp, quiet = TRUE)  # different CRS on purpose

layer <- function(crop_value, soil_value, res) {
  r <- rast(field, res = res, crs = utm)
  x <- init(r, "x") - 409000
  ifel(x %% 4 < 2, crop_value, soil_value)
}
save_tif <- function(r, ..., type = "FLT4S") {
  path <- file.path(root, ...)
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  writeRaster(r, path, datatype = type, overwrite = TRUE)
  path
}

rgb  <- c(layer(50, 150, .05), layer(120, 120, .05), layer(30, 90, .05),
          layer(255, 255, .05))
ms   <- list(red = layer(.05, .25, .1), green = layer(.10, .20, .1),
             `red edge` = layer(.20, .28, .1), nir = layer(.45, .30, .1))
base <- save_tif(layer(700, 700, .05), "base.tif")
dsm  <- layer(701, 700, .05)     # crop is 1 m tall

# --- Metashape layout ---
save_tif(rgb, "metashape", flight, paste0(flight, "_ortho-RGB.tif"), type = "INT1U")
save_tif(c(ms$green, ms$red, ms$`red edge`, ms$nir, layer(1, 1, .1)) * c(1e4, 1e4, 1e4, 1e4, 65535),
         "metashape", flight, paste0(flight, "_ortho-MS.tif"), type = "INT2U")
save_tif(dsm, "metashape", flight, paste0(flight, "_DEM-RGB.tif"))
save_tif(dsm, "metashape", flight, paste0(flight, "_DEM-MS.tif"))

# --- Pix4D layout, including the files that must NOT be used ---
mosaic_dir <- c("pix4d", flight, "3_dsm_ortho", "2_mosaic")
refl_dir   <- c("pix4d", flight, "4_index", "reflectance")
put <- function(r, dir, name, ...) {
  do.call(save_tif, c(list(r), as.list(dir), list(paste0(flight, name)), ...))
}
put(rgb, mosaic_dir, "_transparent_mosaic_group1.tif", type = "INT1U")
put(dsm, c("pix4d", flight, "3_dsm_ortho", "1_dsm"), "_dsm.tif")
put(layer(700.5, 700.5, .05), c("pix4d", flight, "3_dsm_ortho", "1_dsm"), "_dtm.tif")
for (b in names(ms)) {
  put(ms[[b]], refl_dir, paste0("_transparent_reflectance_", b, ".tif"))
}
put(rgb, refl_dir, "_transparent_reflectance_group1.tif")
put(rgb, refl_dir, "_reflectance_merged_5band.tif")

# --- Flat layout ---
save_tif(rgb, "flat", "rgb", paste0(flight, "_transparent_mosaic_group1.tif"), type = "INT1U")
save_tif(dsm, "flat", "dsm", paste0(flight, "_dsm_adjusted.tif"))

run <- function(layout, ..., folder = layout) {
  out <- tempfile("out", root)
  settings <- modifyList(list(layout = layout, folder_path = file.path(root, folder),
                              shapefile_path = shp, base_dsm_path = base,
                              outpath = out), list(...))
  cfg <- tempfile(fileext = ".R")
  writeLines(sprintf("%s <- %s", names(settings),
                     vapply(settings, function(x) paste(deparse(x), collapse = ""), "")), cfg)
  capture.output(res <- suppressMessages(run_pipeline(cfg)))
  csv <- file.path(out, paste0(flight, ".csv"))
  list(status = res$status, out = out, cfg = cfg,
       data = if (file.exists(csv)) read.csv(csv))
}

expect_rgb <- function(d) {
  expect_equal(nrow(d), 4)
  expect_equal(d$Red_mean, rep(50, 4), tolerance = 0.02)
  expect_equal(d$NGRDI_mean, rep(70 / 170, 4), tolerance = 0.02)
  expect_equal(d$AreaPercentage, rep(50, 4), tolerance = 0.02)
  expect_equal(d$PlantHeight, rep(1, 4), tolerance = 0.02)
  expect_equal(d$PH.90, rep(1, 4), tolerance = 0.02)
  expect_equal(d$PlantBiomass, rep(16, 4), tolerance = 0.03)  # 2 x 8 x 1 m
}
expect_ms <- function(d) {
  expect_equal(d$MS_NDVI_mean, rep(.40 / .50, 4), tolerance = 0.02)
  expect_equal(d$MS_NDRE_mean, rep(.25 / .65, 4), tolerance = 0.02)
  expect_equal(d$MS_GNDVI_mean, rep(.35 / .55, 4), tolerance = 0.02)
}

test_that("metashape: both cameras, with height from each", {
  r <- run("metashape")
  expect_equal(r$status, "written")
  expect_rgb(r$data); expect_ms(r$data)
  expect_equal(r$data$MS_PlantHeight, rep(1, 4), tolerance = 0.02)
  expect_equal(r$data$MS_PlantBiomass, rep(16, 4), tolerance = 0.03)
})

test_that("pix4d: MS indices come only from the MS camera", {
  bands <- find_flights_pix4d(file.path(root, "pix4d"))
  ms_files <- basename(bands$bands[[which(bands$type == "MS")]]$path)
  expect_false(any(grepl("group1|merged", ms_files)))
  expect_length(unique(ms_files), 4)
  r <- run("pix4d")
  expect_rgb(r$data); expect_ms(r$data)
  expect_false("MS_PlantHeight" %in% names(r$data))
})

test_that("flat layout works without MS", {
  r <- run("flat")
  expect_rgb(r$data)
  expect_false(any(grepl("^MS_", names(r$data))))
})

test_that("volume does not depend on the resolution setting", {
  for (f in c(1, 2, 8)) {
    expect_equal(run("flat", rgb_aggregation_factor = f)$data$PlantBiomass,
                 rep(16, 4), tolerance = 0.05)
  }
})

test_that("other height methods", {
  expect_equal(run("pix4d", height_method = "DTM")$data$PlantHeight,
               rep(0.5, 4), tolerance = 0.02)
  # Bimodal needs two real peaks, so add a little noise
  set.seed(1)
  noisy <- dsm + init(dsm, function(n) rnorm(n, 0, .03))
  p <- height_bimodal(noisy, plots, c(.1, .9))
  expect_equal(p$PlantHeight, rep(1, 4), tolerance = 0.1)
  expect_false("PlantHeight" %in% names(run("flat", extract_height = FALSE)$data))
})

test_that("bands on different scales fail instead of giving NDVI near 1", {
  dir.create(file.path(root, "bad"))
  file.copy(file.path(root, "pix4d", flight), file.path(root, "bad"), recursive = TRUE)
  save_tif(ms$nir * 65535, "bad", flight, "4_index", "reflectance",
           paste0(flight, "_transparent_reflectance_nir.tif"))
  r <- run("pix4d", folder = "bad")
  expect_equal(r$status, "failed")
  expect_null(r$data)
  expect_match(paste(readLines(file.path(r$out, "processing.log")), collapse = ""),
               "different scales")
})

test_that("existing results are skipped unless overwrite is TRUE", {
  r <- run("flat")
  capture.output(again <- suppressMessages(run_pipeline(r$cfg)))
  expect_equal(again$status, "skipped")
  cat("\noverwrite <- TRUE\n", file = r$cfg, append = TRUE)
  capture.output(again <- suppressMessages(run_pipeline(r$cfg)))
  expect_equal(again$status, "written")
})

test_that("plots sharing a PlotID stay separate", {
  dup <- plots; dup$PlotID <- c("0101", "0101", "0103", "0104")
  # The second one covers only crop, so their cover differs
  dup <- dup[1:2, ]
  st_geometry(dup)[2] <- st_as_sfc(st_bbox(c(xmin = 409004, xmax = 409006,
    ymin = 3660000, ymax = 3660008), crs = 32612))
  path <- file.path(root, "dup.shp"); st_write(dup, path, quiet = TRUE)
  r <- run("flat", shapefile_path = path)
  expect_equal(as.numeric(r$data$PlotID), c(101, 101))
  expect_equal(r$data$AreaPercentage, c(50, 100), tolerance = 0.05)
  expect_equal(nrow(r$data), 2)
  expect_match(paste(readLines(file.path(r$out, "processing.log")), collapse = ""),
               "used more than once")
})

test_that("bad settings are refused", {
  expect_error(run("nope", folder = "flat"), "Unknown layout")
  expect_error(run("flat", ms_indices = "EVI"), "MS camera")
  expect_error(run("flat", base_dsm_path = ""), "base_dsm_path")
})

test_that("split row columns go back to fieldbook numbers", {
  fieldbook <- 1:24
  shifted <- fieldbook + 2 * floor((fieldbook - 1) / 12)
  expect_equal(correct_split_row_columns(data.frame(column = shifted), 1)$column, fieldbook)
  expect_equal(correct_split_row_columns(data.frame(Column = shifted), 1)$Column, fieldbook)
})

test_that("config template lists every setting", {
  env <- new.env(); sys.source("config/template.R", env)
  expect_true(all(names(config_defaults) %in% ls(env)))
})

unlink(root, recursive = TRUE)
