################################################################################
# Runs the four notebooks from one config file, using made-up imagery
# Run from the project folder: Rscript tests/test_notebooks.R
################################################################################
suppressPackageStartupMessages({
  library(FIELDimageR); library(FIELDimageR.Extra); library(terra); library(sf)
  library(tidyverse); library(logging); library(testthat)
})
source("R/config.R"); source("R/field_layout.R")
source("R/find_flights.R"); source("R/extract_functions.R")
pdf(NULL)

root <- tempfile("notebooks"); dir.create(root)

#' Run a notebook's code from R/, as RStudio does, with another config file
run_notebook <- function(name, config, mocks = list()) {
  script <- tempfile(fileext = ".R")
  suppressWarnings(knitr::purl(file.path("R", name), script, quiet = TRUE))
  code <- readLines(script)
  line <- grep("^config_file <- ", code)
  stopifnot(length(line) == 1)   # the only line a user has to change
  code[line] <- paste("config_file <-", deparse(config))
  writeLines(code, script)
  env <- list2env(mocks, parent = globalenv())
  old <- setwd("R"); on.exit(setwd(old))
  capture.output(suppressWarnings(suppressMessages(source(script, local = env))))
  env
}

# Stands in for clicking the four corners; numbers plots as FIELDimageR does
click_corners <- function(mosaic, ncols, nrows, fieldMap, fieldData, PlotID) {
  box <- st_as_sfc(st_bbox(mosaic))
  grid <- st_sf(geometry = st_make_grid(box, n = c(ncols, nrows)))
  grid$ID <- seq_len(nrow(grid))
  grid$PlotID <- as.character(t(fieldMap[nrow(fieldMap):1, ]))
  fieldData$PlotID <- as.character(fieldData[[PlotID]])
  merge(grid, fieldData, by = "PlotID")
}
mocks <- list(fieldView = function(mosaic, ..., editor = FALSE) if (editor) mosaic,
              fieldShape_render = click_corners)

test_that("the example config reproduces the published maize fieldmap", {
  cfg <- read_config("config/example_2024_maize.R")
  config <- file.path(root, "maize.R")
  writeLines(c(readLines("config/example_2024_maize.R"),
               sprintf("fieldmap_path <- '%s/maize_map.csv'", root)), config)
  run_notebook("create_fieldmap.Rmd", config)
  new <- read.csv(file.path(root, "maize_map.csv"))
  published <- read.csv("fieldmaps/2024_Maize_Fieldmap.csv")
  by_plot <- function(d) {
    d <- d[order(d$plot), c("range", "column", "plot")]
    rownames(d) <- NULL
    d
  }
  expect_equal(by_plot(new), by_plot(published))
  expect_equal(cfg$fieldmap_path,
               file.path(project_root, "fieldmaps/example_2024_maize_Fieldmap.csv"))

  # and its orientation settings match the published shapefile
  m <- arrange_plots(published, cfg$starting_corner, cfg$field_orientation)
  shp <- st_read(cfg$shapefile_path, quiet = TRUE)
  xy <- scale(st_coordinates(suppressWarnings(st_centroid(st_geometry(shp)))))
  corner <- function(x, y) as.character(shp$plot[which.max(x * xy[, 1] + y * xy[, 2])])
  expect_equal(c(m[1, 1], m[1, ncol(m)], m[nrow(m), 1], m[nrow(m), ncol(m)]),
               c(corner(-1, 1), corner(1, 1), corner(-1, -1), corner(1, -1)))
})

test_that("starting_corner is where the lowest plot goes", {
  d <- expand.grid(column = 1:4, range = 1:3)
  d$plot <- d$range * 100 + d$column
  for (o in c("horizontal", "vertical")) {
    at <- function(corner) arrange_plots(d, corner, o)
    expect_equal(at("top-left")[1, 1], "101")
    expect_equal(at("top-right")[1, ncol(at("top-right"))], "101")
    expect_equal(at("bottom-left")[nrow(at("bottom-left")), 1], "101")
    m <- at("bottom-right"); expect_equal(m[nrow(m), ncol(m)], "101")
  }
  expect_equal(dim(arrange_plots(d, "top-left", "horizontal")), c(4, 3))
  expect_equal(dim(arrange_plots(d, "top-left", "vertical")), c(3, 4))
  expect_error(arrange_plots(d[-1, ], "top-left", "vertical"), "full grid")
})

test_that("all steps run from one config file", {
  # 4 planted columns + 1 split set (2 empty) = 6 columns, 3 ranges, 2 m plots.
  # Column c, range r is 0.1 * c + r / 100 m tall. No type column, on purpose.
  field <- expand.grid(column = 1:4, range = 1:3)
  field$plot <- field$range * 100 + field$column
  field$Line <- c("A", "B")
  write.csv(field, file.path(root, "Fieldbook.csv"), row.names = FALSE)
  r <- rast(ext(409000, 409006, 3660000, 3660012), res = .05, crs = "EPSG:32612")
  range_no <- 1 + floor((init(r, "x") - 409000) / 2)
  shifted  <- 6 - floor((init(r, "y") - 3660000) / 2)   # column 1 at the top
  column   <- ifel(shifted <= 2, shifted, ifel(shifted >= 5, shifted - 2, NA))
  tall     <- 0.1 * column + range_no / 100
  green <- ifel(is.na(column), 0, 1)
  imagery <- file.path(root, "flights"); dir.create(file.path(imagery, "rgb"), recursive = TRUE)
  dir.create(file.path(imagery, "dsm"))
  writeRaster(init(r, 700), file.path(root, "base.tif"))
  for (d in c("6_1_2025_T_RGB", "6_9_2025_T_RGB", "6_20_2025_T_RGB", "7_1_2025_T_RGB")) {
    writeRaster(c(ifel(green == 1, 50, 150), init(r, 120), ifel(green == 1, 30, 90)),
                file.path(imagery, "rgb", paste0(d, "_transparent_mosaic_group1.tif")),
                datatype = "INT1U")
    writeRaster(ifel(is.na(tall), 700, 700 + tall),
                file.path(imagery, "dsm", paste0(d, "_dsm.tif")))
  }
  p <- function(...) deparse(file.path(root, ...))
  config <- file.path(root, "my_trial.R")
  writeLines(c(
    paste("fieldbook_path <-", p("Fieldbook.csv")),
    paste("fieldmap_path <-", p("map.csv")), paste("shapefile_path <-", p("plots.shp")),
    paste("outpath <-", p("out")), paste("report_pdf <-", p("figures", "report.pdf")),
    "n_split <- 1", "starting_corner <- 'top-left'", "field_orientation <- 'horizontal'",
    paste("shapefile_ortho_path <-", p("flights", "rgb", "6_1_2025_T_RGB_transparent_mosaic_group1.tif")),
    "shapefile_aggregation_factor <- 2", "layout <- 'flat'",
    paste("folder_path <-", p("flights")), paste("base_dsm_path <-", p("base.tif")),
    "genotype_col <- 'Line'"), config)

  run_notebook("create_fieldmap.Rmd", config)
  run_notebook("create_shapefile.Rmd", config, mocks)
  expect_true(all(c("PlotID", "plot", "range", "column") %in%
                    names(st_read(file.path(root, "plots.shp"), quiet = TRUE))))

  capture.output(status <- suppressMessages(run_pipeline(config)))
  expect_equal(status$status, rep("written", 4))
  out <- read.csv(file.path(root, "out", "6_1_2025_T_RGB.csv"))
  planted <- out[out$plot %in% field$plot, ]
  expect_equal(nrow(planted), 12)
  # Right plot in the right place, with column numbers back to the fieldbook's
  expect_equal(planted$column, planted$plot %% 100)
  expect_equal(planted$PlantHeight, 0.1 * planted$plot %% 100 + planted$plot %/% 100 / 100,
               tolerance = 0.02)

  explored <- run_notebook("plot_data.Rmd", config)
  expect_setequal(na.omit(unique(explored$combine_data$genotype)), c("A", "B"))
  expect_true("plant_height" %in% explored$plot_vars)
  run_notebook("generate_report.Rmd", config)
  expect_gt(file.size(file.path(root, "figures", "report.pdf")), 5000)

  # Files that may have been edited by hand are not replaced
  expect_error(run_notebook("create_fieldmap.Rmd", config), "already exists")
  expect_error(run_notebook("create_shapefile.Rmd", config, mocks), "already exists")
})

test_that("config paths and mistakes", {
  expect_equal(full_path("Z:/x"), "Z:/x")
  expect_equal(full_path("~/x"), "~/x")
  expect_equal(full_path("a/b"), file.path(project_root, "a/b"))
  bad <- file.path(root, "bad.R"); writeLines("n_splits <- 1", bad)
  expect_message(read_config(bad), "n_splits")
  expect_error(suppressMessages(read_config(bad, "fieldbook_path")), "fieldbook_path")
  expect_error(read_config("config/nope.R"), "not found")
})

unlink(root, recursive = TRUE)
