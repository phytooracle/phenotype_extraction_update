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
| `R/find_flights.R` | Where the files are for each processing software |
| `R/extract_functions.R`, `R/load_results.R` | Functions used by the scripts above |
| `tests/test_pipeline.R` | Tests |

> **This repository is public.** Do not commit field data. `.gitignore` blocks fieldmaps, shapefiles, outputs, figures and trial configs, apart from the 2024 maize example.

# Table of Contents

- [Download the GitHub repo](#download-the-github-repo)
- [Install FieldImageR](#install-fieldimager)
- [Create fieldmap and shapefile](#create-fieldmap-and-shapefile)
- [Run phenotype extraction](#run-phenotype-extraction)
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

## Create fieldmap and shapefile

Run `R/create_fieldmap.Rmd`, then `R/create_shapefile.Rmd`. The shapefile needs a unique `PlotID` field.

> **Note:** Generating the fieldmap and shapefile is the responsibility of the graduate student or postdoc in charge of the project. These files are generated once per season and shared with the lab member who will be running processing.

## Run phenotype extraction

1. Copy `config/template.R` to a new file, for example `config/sorghum_2025.R`, and fill it in.
2. Run it, either way:
   - **RStudio:** open `R/extract_all_phenotypes_fieldimager.R`, set `config_file` at the top, set the working directory to the project folder, and click Source.
   - **Terminal:** `Rscript R/extract_all_phenotypes_fieldimager.R config/sorghum_2025.R`

Flights that already have a CSV in `outpath` are skipped, so you can rerun it as new flights arrive. Set `overwrite <- TRUE` to redo them. If a flight fails, no CSV is written; see `processing.log` in the output folder.

Set `layout` to match how the flight folders are organized:

| `layout` | Files used |
|---|---|
| `metashape` | `{flight}/{flight}_ortho-RGB.tif`, `_ortho-MS.tif`, `_DEM-RGB.tif`, `_DEM-MS.tif` |
| `pix4d` | `3_dsm_ortho/2_mosaic/*_transparent_mosaic_group1.tif`, `3_dsm_ortho/1_dsm/{flight}_dsm.tif`, and `4_index/reflectance/*_reflectance_` `red`, `green`, `red edge` and `nir` `.tif` |
| `flat` | `rgb/{flight}_transparent_mosaic_group1.tif`, `dsm/{flight}_dsm*.tif` |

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
- **`PlantBiomass`** was too small, by a factor that depended on the pixel sizes of the ortho and DSM (16 times when they matched and the aggregation factor was 4). Do not compare old and new values.

## Add a new folder layout

Only `R/find_flights.R` knows about folders and file names. Copy one of the `find_flights_*()` functions, change the paths, add it to `flight_finders` at the bottom of the file, and use its name as `layout` in your config.

## Tests

`Rscript tests/test_pipeline.R` runs every layout on small made-up fields with known answers.
