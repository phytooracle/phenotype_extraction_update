################################################################################
# FIELDimageR Installation Script
################################################################################
# Purpose: Install all required packages for drone image phenotype extraction
# Set options for cleaner installation
options(repos = c(CRAN = "https://cloud.r-project.org"))

################################################################################
# 1. Install CRAN Packages
################################################################################

cat("\n=== Installing CRAN Packages ===\n")

cran_packages <- c(
  # Spatial data handling
  'terra', 'sf', 'stars', 'mapview', 'leafsync', 'mapedit', 'lwgeom',
  # Data manipulation
  'dplyr', 'tidyr', 'purrr', 'readr', 'janitor',
  # Visualization
  'ggplot2', 'cowplot', 'tidyverse', 'pacman',
  # Utilities
  'devtools', 'logging', 'this.path', 'fs',
  # Statistical/ML
  'caret', 'nlme',
  # Geospatial extras
  'exactextractr', 'DescTools', 'fields',
  # Parallel processing
  'doParallel',
  # Package development
  'attempt', 'config', 'DT', 'git2r',
  # Archive handling
  'archive'
)

# Install missing packages
new_packages <- cran_packages[!(cran_packages %in% installed.packages()[,"Package"])]
if(length(new_packages) > 0) {
  cat("Installing:", paste(new_packages, collapse = ", "), "\n")
  install.packages(new_packages)
} else {
  cat("All CRAN packages already installed.\n")
}

################################################################################
# 2. Install Bioconductor Packages
################################################################################

cat("\n=== Installing Bioconductor Packages ===\n")

if (!requireNamespace("BiocManager", quietly = TRUE)) {
  install.packages("BiocManager")
}

if (!requireNamespace("EBImage", quietly = TRUE)) {
  BiocManager::install("EBImage")
  cat("EBImage installed.\n")
} else {
  cat("EBImage already installed.\n")
}

################################################################################
# 3. Install FIELDimageR from GitHub
################################################################################

cat("\n=== Installing FIELDimageR ===\n")
# Download and build FIELDimageR
download.file(
  "https://github.com/OpenDroneMap/FIELDimageR/archive/refs/heads/master.zip",
  destfile = "FIELDimageR-master.zip"
)

unzip("FIELDimageR-master.zip")
file.rename("FIELDimageR-master", "FIELDimageR")

# Build package
system("R CMD build FIELDimageR")

# Install the built package
fieldimageR_filename <- list.files(pattern = "FIELDimageR_.*\\.tar\\.gz$")
if (length(fieldimageR_filename) == 1) {
  install.packages(fieldimageR_filename, repos = NULL, type = "source")
  cat("FIELDimageR installed successfully.\n")
} else {
  stop("Error: Could not find FIELDimageR tar.gz file")
}

################################################################################
# 4. Install FIELDimageR.Extra from GitHub
################################################################################

cat("\n=== Installing FIELDimageR.Extra ===\n")
# Download and build FIELDimageR.Extra
download.file(
  "https://github.com/filipematias23/FIELDimageR.Extra/archive/refs/heads/main.zip",
  destfile = "FIELDimageR.Extra-main.zip"
)

unzip("FIELDimageR.Extra-main.zip")
file.rename("FIELDimageR.Extra-main", "FIELDimageR.Extra")

# Build package
system("R CMD build FIELDimageR.Extra")

# Install the built package
fieldimageR_Extra_filename <- list.files(pattern = "FIELDimageR\\.Extra_.*\\.tar\\.gz$")
if (length(fieldimageR_Extra_filename) == 1) {
  install.packages(fieldimageR_Extra_filename, repos = NULL, type = "source")
  cat("FIELDimageR.Extra installed successfully.\n")
} else {
  stop("Error: Could not find FIELDimageR.Extra tar.gz file")
}

################################################################################
# 5. Cleanup
################################################################################

cat("\n=== Cleaning up temporary files ===\n")
# Remove directories
unlink("FIELDimageR", recursive = TRUE)
unlink("FIELDimageR.Extra", recursive = TRUE)

# Remove zip files
file.remove("FIELDimageR-master.zip")
file.remove("FIELDimageR.Extra-main.zip")

# Remove tar.gz files
file.remove(fieldimageR_filename)
file.remove(fieldimageR_Extra_filename)

cat("\n=== Installation Complete ===\n")
cat("All packages installed successfully!\n")
cat("You can now proceed to create_fieldmap.Rmd\n")

################################################################################
# 6. Verification
################################################################################

cat("\n=== Verifying Installation ===\n")
required_libs <- c("FIELDimageR", "FIELDimageR.Extra", "terra", "sf", 
                   "dplyr", "logging", "this.path")

verification_results <- sapply(required_libs, function(pkg) {
  result <- requireNamespace(pkg, quietly = TRUE)
  cat(sprintf("%-25s: %s\n", pkg, ifelse(result, "✓ OK", "✗ MISSING")))
  return(result)
})

if (all(verification_results)) {
  cat("\n✓ All required packages are installed and loadable.\n")
} else {
  cat("\n✗ Some packages failed to install. Please check errors above.\n")
}
