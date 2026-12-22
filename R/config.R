################################################################################
# Reading a trial's config file
# Used by every step, so each trial is described in one place
################################################################################

# The project folder. Notebooks run from R/, scripts from the project folder.
project_root <- normalizePath(if (file.exists("R/config.R")) "." else "..",
                              winslash = "/")

# Used for any setting the config file leaves out. NULL paths are filled in by
# read_config().
config_defaults <- list(
  # Files
  fieldbook_path = NULL, fieldmap_path = NULL, shapefile_path = NULL,
  outpath = NULL, report_pdf = NULL,
  # Fieldmap and shapefile
  n_split = 0,
  shapefile_ortho_path = NULL, shapefile_aggregation_factor = 8,
  starting_corner = "top-left", field_orientation = "horizontal",
  # Extraction
  layout = NULL, folder_path = NULL, base_dsm_path = NULL, ms_base_dsm_path = NA,
  overwrite = FALSE,
  extract_height = TRUE, height_method = "DSM0", height_percentiles = c(0.1, 0.9),
  rgb_aggregation_factor = 4, ms_aggregation_factor = 2,
  rgb_indices = c("NGRDI", "BGI", "GLI", "BI", "SI", "VARI"),
  ms_indices = c("NGRDI", "NDVI", "NDRE", "GNDVI"),
  ms_soil_ndvi_threshold = 0.3,
  # Plots and report
  plot_col = "plot", genotype_col = "genotype",
  filter_col = NULL, filter_val = NULL,
  color_col = NULL, linetype_col = NULL, heatmap_var = "plant_height",
  exclude_dates = NULL, max_ph_90 = NULL, rescale = NULL,
  pdf_width = 14, pdf_height = 8.5
)

is_unset <- function(x) is.null(x) || length(x) == 0 || is.na(x[1]) || x[1] == ""

#' Make a path relative to the project folder into a full path
full_path <- function(path) {
  if (is_unset(path) || grepl("^([/~\\\\]|[A-Za-z]:)", path)) return(path)
  file.path(project_root, path)
}

#' Read a config file
#'
#' Fills in defaults and turns every path into a full path. Output files that
#' are not set are named after the config file.
#'
#' @param config_file Path to the config, relative to the project folder
#' @param needed Settings this step cannot run without
read_config <- function(config_file, needed = character()) {
  file <- full_path(config_file)
  if (!file.exists(file)) {
    stop("Config file not found: ", file,
         "\nCopy config/template.R, fill it in, and set config_file to its name.")
  }
  env <- new.env()
  sys.source(file, envir = env)
  user <- as.list(env)
  unknown <- setdiff(names(user), names(config_defaults))
  if (length(unknown) > 0) {
    message("Settings in the config that nothing uses (check the spelling): ",
            paste(unknown, collapse = ", "))
  }
  cfg <- config_defaults
  cfg[names(user)] <- user   # keeps settings the user set to NULL

  trial <- tools::file_path_sans_ext(basename(file))
  default_paths <- c(fieldmap_path  = sprintf("fieldmaps/%s_Fieldmap.csv", trial),
                     shapefile_path = sprintf("shapefile/%s.shp", trial),
                     outpath        = sprintf("outputs/%s", trial),
                     report_pdf     = sprintf("figures/%s_drone_metrics.pdf", trial))
  for (p in names(default_paths)) {
    if (is_unset(cfg[[p]])) cfg[[p]] <- default_paths[[p]]
  }

  unset <- needed[vapply(needed, function(n) is_unset(cfg[[n]]), logical(1))]
  if (length(unset) > 0) {
    stop("Not set in ", basename(file), ": ", paste(unset, collapse = ", "))
  }

  paths <- c(names(default_paths), "fieldbook_path", "shapefile_ortho_path",
             "folder_path", "base_dsm_path", "ms_base_dsm_path")
  for (p in paths) if (!is.null(cfg[[p]])) cfg[[p]] <- full_path(cfg[[p]])
  cfg
}

#' Stop rather than replace a file that may have been edited by hand
stop_if_exists <- function(path, what) {
  if (file.exists(path)) {
    stop(sprintf(paste("%s already exists and will not be replaced: %s\nTo make",
                       "it again, rename or delete that file first."), what, path))
  }
}
