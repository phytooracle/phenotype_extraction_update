# Phenotype Extraction

Extracts plot-level phenotypes from drone orthomosaics using [FIELDimageR](https://github.com/OpenDroneMap/FIELDimageR): vegetation indices, canopy cover, plant height and canopy volume. Works with Metashape and Pix4D outputs.

| File | What it does |
|---|---|
| `R/install_fieldimager.R` | Installs the packages |
| `R/create_fieldmap.Rmd` | Fieldbook to fieldmap |
| `R/create_shapefile.Rmd` | Plot boundaries |
| `R/extract_all_phenotypes_fieldimager.R` | **Runs the extraction** |
| `R/plot_data.Rmd` | Explore the results |
| `R/generate_report.Rmd` | PDF report |
| `config/template.R` | Settings to copy for each trial |
| `config/example_2024_maize.R` | A filled-in example |
| `R/find_flights.R` | Where the files are for each processing software |
| `R/config.R`, `R/field_layout.R`, `R/extract_functions.R`, `R/load_results.R` | Functions used by the scripts above |
| `tests/` | Tests |

> **This repository is public.** Do not commit field data. `.gitignore` blocks fieldmaps, shapefiles, outputs, figures and trial configs, apart from the 2024 maize example.

# Table of Contents

- [Download the GitHub repo](#download-the-github-repo)
- [Install FieldImageR](#install-fieldimager)
- [Set up a trial](#set-up-a-trial)
- [Create fieldmap and shapefile](#create-fieldmap-and-shapefile)
- [Run phenotype extraction](#run-phenotype-extraction)
- [Plot the results](#plot-the-results)
- [Output](#output)
- [Add a new folder layout](#add-a-new-folder-layout)

## Download the GitHub repo

Download the repo by clicking Code > Download ZIP:

![Alt text](img/download_zip.png?raw=true "Title")

Now, extract the contents of the ZIP file:

![Alt text](img/extract_zip.png?raw=true "Title")

Copy the path of the folder:

![Alt text](img/contents_filepath.png?raw=true "Title")

In RStudio, set the working directory to this copied path:

![Alt text](img/set_wd.png?raw=true "Title")

![Alt text](img/home_dir.png?raw=true "Title")

## Install FieldImageR

Run `R/install_fieldimager.R`.

## Set up a trial

Every step reads the same config file, so each trial is described once.

1. Copy `config/template.R` and name it after the trial, for example `config/sorghum_2025.R`.
2. Fill it in. See `config/example_2024_maize.R` for an example.
3. At the top of each step, change the one line that says which trial to use:

   ```r
   config_file <- "config/sorghum_2025.R"
   ```

Files made by one step are found by the next. They are named after the config file unless you set their paths yourself.

## Create fieldmap and shapefile

Run `R/create_fieldmap.Rmd`, then `R/create_shapefile.Rmd`. Neither step replaces a file that already exists, so a shapefile you adjusted in QGIS is safe. To make one again, rename or delete the old file first.

If you already have a shapefile, set `shapefile_path` in the config and skip this step. It needs a `PlotID` field with a different value for each plot.

> **Note:** Generating the fieldmap and shapefile is the responsibility of the graduate student or postdoc in charge of the project. These files are generated once per season and shared with the lab member who will be running processing.

## Run phenotype extraction

- **RStudio:** open `R/extract_all_phenotypes_fieldimager.R`, set `config_file` at the top, set the working directory to the project folder, and click Source.
- **Terminal:** `Rscript R/extract_all_phenotypes_fieldimager.R config/sorghum_2025.R`

Flights that already have a CSV in `outpath` are skipped, so you can rerun it as new flights arrive. Set `overwrite <- TRUE` to redo them. If a flight fails, no CSV is written; see `processing.log` in the output folder.

Set `layout` to match how the flight folders are organized:

| `layout` | Files used |
|---|---|
| `metashape` | `{flight}/{flight}_ortho-RGB.tif`, `_ortho-MS.tif`, `_DEM-RGB.tif`, `_DEM-MS.tif` |
| `pix4d` | `3_dsm_ortho/2_mosaic/*_transparent_mosaic_group1.tif`, `3_dsm_ortho/1_dsm/{flight}_dsm.tif`, and `4_index/reflectance/*_reflectance_` `red`, `green`, `red edge` and `nir` `.tif` |
| `flat` | `rgb/{flight}_transparent_mosaic_group1.tif`, `dsm/{flight}_dsm*.tif` |

## Plot the results

Run `R/plot_data.Rmd` to explore the results, or `R/generate_report.Rmd` for a PDF.

## Output

One CSV per flight with one row per plot.

| Columns | Source |
|---|---|
| `Red_mean`, `NGRDI_mean`, ... | RGB camera |
| `AreaPercentage` | Canopy cover (%), RGB camera |
| `PlantHeight`, `PH.10`, `PH.90` | Mean and percentile height (m) |
| `PlantBiomass` | Canopy volume (m³) |
| `MS_NDVI_mean`, `MS_NDRE_mean`, ... | Multispectral camera |
| `MS_PlantHeight`, ... | Multispectral DEM (Metashape only) |

The two cameras are never combined.

### Results from earlier versions

- **NDVI and NDRE from Pix4D flights** mixed the RGB camera's bands with the MS camera's NIR and red edge. Rerun those flights into a new output folder. The corrected columns start with `MS_`.
- **`PlantBiomass`** (and `MS_PlantBiomass`) was wrong by the ratio of two pixel areas: the DSM's, and the ortho's after resolution reduction. With the default settings, Pix4D values were about 16 times too small. Metashape values were about right for RGB and 4 times too large for MS. Do not compare old and new values.
- **`starting_corner`** in `create_shapefile.Rmd` used to mean the opposite corner when `field_orientation` was `"horizontal"`. It now means the corner it names.

## Add a new folder layout

Only `R/find_flights.R` knows about folders and file names. Copy one of the `find_flights_*()` functions, change the paths, add it to `flight_finders` at the bottom of the file, and use its name as `layout` in your config.

## Tests

`Rscript tests/test_pipeline.R` runs the extraction with every layout on small made-up fields with known answers. `Rscript tests/test_notebooks.R` runs the four notebooks from one config file.
