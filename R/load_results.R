################################################################################
# Load extraction results for plotting
# Shared by plot_data.Rmd and generate_report.Rmd
################################################################################

#' Combine all flight CSVs and add fieldbook information
#'
#' @param data_folder Folder of CSVs from extract_all_phenotypes_fieldimager.R
#' @param fieldbook_path Fieldbook CSV
#' @param genotype_col Fieldbook column to use as "genotype"
#' @param plot_col Fieldbook column holding the plot number
#' @param filter_col,filter_val Keep only plots where filter_col is one of
#'   filter_val. NULL keeps everything.
#' @param exclude_dates Dates to leave out, as "MM_DD_YYYY"
#' @param max_ph_90 Drop rows with ph_90 at or above this height (m). NULL keeps all.
#' @param rescale Divide columns by a number on some dates, for example
#'   list(dates = "06_13_2025", divide = c(red_mean = 100, nir_mean = 32768))
#' @return List: all (every plot), filtered (after the filters), vars (phenotypes)
load_results <- function(data_folder, fieldbook_path, genotype_col = "genotype",
                         plot_col = "plot", filter_col = NULL, filter_val = NULL,
                         exclude_dates = NULL, max_ph_90 = NULL, rescale = NULL) {

  to_date <- function(x) as.Date(x, format = "%m_%d_%Y")

  # --- Flight CSVs ---
  files <- list.files(data_folder, pattern = "\\.csv$", full.names = TRUE)
  dates <- str_extract(basename(files), "^\\d{1,2}_\\d{1,2}_\\d{4}")
  if (anyNA(dates)) {
    message("Ignoring files that do not start with a date: ",
            paste(basename(files)[is.na(dates)], collapse = ", "))
  }
  files <- files[!is.na(dates)]
  dates <- dates[!is.na(dates)]
  if (length(files) == 0) stop("No flight CSVs found in: ", data_folder)

  drone <- map2(files, dates, function(f, d) {
    read_csv(f, col_types = cols(.default = "c"), name_repair = "minimal") %>%
      clean_names() %>%
      mutate(date = to_date(d))
  }) %>%
    bind_rows()

  if (!"plot" %in% names(drone)) drone$plot <- drone$plot_id
  id_cols <- c("date", "plot", "plot_id", "id", "range", "column", "row", "geometry")
  drone <- drone %>%
    # geometry and the ortho's alpha band were left in some older CSVs
    select(-any_of("geometry"), -matches("^x\\d+_\\d+_\\d{4}_.*_mean$")) %>%
    mutate(across(any_of(c("plot", "id", "range", "column")), as.integer))

  # Phenotypes are the remaining columns that hold numbers
  candidates <- setdiff(names(drone), id_cols)
  numeric_cols <- map(set_names(candidates),
                      ~ suppressWarnings(as.numeric(drone[[.x]])))
  vars <- candidates[map_lgl(numeric_cols, ~ any(!is.na(.x)))]
  drone[vars] <- numeric_cols[vars]

  drone <- filter(drone, !date %in% to_date(exclude_dates %||% character()))

  if (!is.null(rescale)) {
    rows <- drone$date %in% to_date(rescale$dates)
    for (v in names(rescale$divide)) {
      drone[[v]][rows] <- drone[[v]][rows] / rescale$divide[[v]]
    }
  }

  # --- Fieldbook ---
  fieldbook <- read_csv(fieldbook_path, show_col_types = FALSE) %>% clean_names()
  need <- function(col) {
    col <- make_clean_names(col)
    if (!col %in% names(fieldbook)) {
      stop(sprintf("Column '%s' is not in the fieldbook. Available: %s", col,
                   paste(names(fieldbook), collapse = ", ")))
    }
    col
  }
  fieldbook$plot <- as.integer(fieldbook[[need(plot_col)]])
  fieldbook$genotype <- as.character(fieldbook[[need(genotype_col)]])
  if (!is.null(filter_col)) filter_col <- need(filter_col)
  fieldbook <- fieldbook %>%
    filter(!is.na(plot)) %>%
    select(-any_of(setdiff(names(drone), "plot")))
  if (anyDuplicated(fieldbook$plot)) {
    stop("Plot numbers repeat in the fieldbook. Is plot_col right?")
  }

  all <- left_join(drone, fieldbook, by = "plot") %>% arrange(date, plot)
  if (all(is.na(all$genotype))) {
    stop("No plot numbers match between the results and the fieldbook")
  }

  # --- Filters ---
  filtered <- all
  if (!is.null(filter_col)) {
    filtered <- filter(filtered, .data[[filter_col]] %in% filter_val)
    if (nrow(filtered) == 0) {
      stop(sprintf("No plots have %s = %s. Values present: %s", filter_col,
                   paste(filter_val, collapse = " or "),
                   paste(unique(all[[filter_col]]), collapse = ", ")))
    }
  }
  if (!is.null(max_ph_90)) {
    n <- nrow(filtered)
    filtered <- filter(filtered, is.na(ph_90) | ph_90 < max_ph_90)
    cat(sprintf("Dropped %d rows with ph_90 >= %s\n", n - nrow(filtered), max_ph_90))
  }

  cat(sprintf("Loaded %d rows, %d dates; %d rows after filters\nPhenotypes: %s\n",
              nrow(all), n_distinct(all$date), nrow(filtered),
              paste(vars, collapse = ", ")))
  list(all = all, filtered = filtered, vars = vars)
}

#' Boxplot of one phenotype by flight date
plot_box <- function(data, var) {
  labels <- strftime(sort(unique(data$date)), "%m_%d")
  ggplot(data, aes(factor(strftime(date, "%m_%d"), levels = unique(labels)),
                   .data[[var]])) +
    geom_boxplot(na.rm = TRUE) +
    theme_bw() +
    labs(title = var, x = "Date (MM_DD)", y = var)
}

#' Smoothed trend of one phenotype over the season
plot_trend <- function(data, var, color_col = NULL, linetype_col = NULL) {
  color_col <- make_clean_names(color_col %||% "genotype")
  p <- ggplot(data, aes(date, .data[[var]], color = factor(.data[[color_col]]))) +
    geom_smooth(se = FALSE, method = "loess", formula = y ~ x, na.rm = TRUE) +
    theme_bw() +
    theme(legend.position = "none") +
    labs(title = var, x = "Date", y = var)
  if (!is.null(linetype_col)) {
    linetype_col <- make_clean_names(linetype_col)
    p <- p + aes(linetype = factor(.data[[linetype_col]]),
                 group = interaction(.data[[color_col]], .data[[linetype_col]]))
  }
  p
}
