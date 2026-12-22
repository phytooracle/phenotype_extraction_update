################################################################################
# Field layout, used by create_shapefile.Rmd
################################################################################

#' Arrange plot numbers the way they sit in the image
#'
#' @param data Fieldmap with plot, range and column
#' @param starting_corner Corner of the image holding the lowest range and column
#' @param field_orientation "horizontal": each column number is a line of plots
#'   running left-right. "vertical": running top-bottom.
#' @return Matrix of plot numbers; first row = top of the image, first column = left
arrange_plots <- function(data, starting_corner, field_orientation) {
  row <- match(as.numeric(data$column), sort(unique(as.numeric(data$column))))
  col <- match(as.numeric(data$range), sort(unique(as.numeric(data$range))))
  if (anyDuplicated(paste(row, col))) {
    stop("Two plots in the fieldmap have the same range and column")
  }
  if (nrow(data) != max(row) * max(col)) {
    stop(sprintf("The fieldmap is not a full grid: %d columns x %d ranges needs %d plots, but it has %d",
                 max(row), max(col), max(row) * max(col), nrow(data)))
  }
  m <- matrix(NA_character_, max(row), max(col))
  m[cbind(row, col)] <- as.character(data$plot)

  if (field_orientation == "vertical") m <- t(m)
  if (grepl("right", starting_corner)) m <- m[, ncol(m):1, drop = FALSE]
  if (grepl("bottom", starting_corner)) m <- m[nrow(m):1, , drop = FALSE]
  m
}
