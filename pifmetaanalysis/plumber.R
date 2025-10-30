#* @apiTitle Pathogen Meta-Analysis API
#* @apiDescription Exposes endpoints for processing and analyzing food pathogen data.

library(plumber)
library(tidyr)
library(jsonlite)
library(base64enc)
library(metafor)
library(sqldf)
library(tm)
library(wordcloud)
library(SnowballC)
library(plotrix)
library(ggplot2)
library(tidyverse)
library(ggridges)
library(dplyr)
library(rmarkdown)
library(knitr)
library(kableExtra)
library(lsmeans)
library(tinytex)

source("R/bacteria_data_prep.R")
source("R/bacteria_descriptive_stats.R")
source("R/protozoans_data_prep.R")
source("R/protozoans_descriptive_stats.R")
source("R/virus_data_prep.R")
source("R/virus_descriptive_stats.R")
source("R/wordclouds.R")
source("R/pooled_prevalence_analysis.R")
source("R/multilevel_meta_analysis.R")
source("R/report_generation.R")

function(req, res) {
  res$setHeader("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
  res$setHeader("Access-Control-Allow-Headers", "Content-Type, Authorization")

  if (req$REQUEST_METHOD == "OPTIONS") {
    res$status <- 200
    return(list())
  } else {
    forward()
  }
}

#* Run data preprocessing on pathogen data
#* @post /data-prep
#* @serializer json
function(req, res) {
  tryCatch({
    input <- fromJSON(req$postBody)
    data <- as.data.frame(input$dataset)
    
    prep_data <- NULL

    if (input$pathogen == "Bacteria") {
      prep_data <- bacteria_data_prep(data)
    }
    else if (input$pathogen == "Protozoans") {
      prep_data <- protozoans_data_prep(data)
    }
    else if (input$pathogen == "Virus") {
      prep_data <- virus_data_prep(data)
    }

    res$status <- 200
    return(prep_data)
  }, error = function(e) {
    res$status <- 400
    list(error = e$message)
  })
}

#* Run descriptive stats on pathogen data
#* @post /descriptive-stats
#* @serializer json
function(req, res) {
  tryCatch({
    input <- fromJSON(req$postBody)
    data <- as.data.frame(input$dataset)

    descriptive_stats <- NULL

    if (input$pathogen == "Bacteria") {
      descriptive_stats <- bacteria_generate_descriptive_stats(data)
    }
    else if (input$pathogen == "Protozoans") {
      descriptive_stats <- protozoans_generate_descriptive_stats(data)
    }
    else if (input$pathogen == "Virus") {
      descriptive_stats <- virus_generate_descriptive_stats(data)
    }

    res$status <- 200
    return(descriptive_stats)
  }, error = function(e) {
    res$status <- 400
    list(error = e$message)
  })
}

#* Run food wordclouds analysis on pathogen data
#* @post /wordcloud-food-stats
#* @serializer json
function(req, res) {
  tryCatch({
    input <- fromJSON(req$postBody)
    if (!"Label" %in% colnames(input)) {
      stop("The input data must contain a 'Label' column.")
    }
    data <- as.data.frame(input)
    food_wordcloud <- generate_food_wordcloud(data)
    # Encode each image as base64
    encode <- function(img) {
      base64encode(img)
    }
    response <- list(
      food_wordcloud = encode(food_wordcloud)
    )
    res$status <- 200
    return(response)
  }, error = function(e) {
    res$status <- 400
    return(list(error = e$message))
  })
}

#* Run analytical methods wordclouds analysis on pathogen data
#* @post /wordcloud-analytical-methods-stats
#* @serializer json
function(req, res) {
  tryCatch({
    input <- fromJSON(req$postBody)
    # additional check for 'EssayDet' or 'EssayEnum' columns
    if (!("Prevalence_EssayDet" %in% colnames(input) || "Count_EssayEnum" %in% colnames(input))) {
      stop("The input data must contain at least one of 'Prevalence_EssayDet' or 'Count_EssayEnum' columns.")
    }
    data <- as.data.frame(input)
    analytical_methods_wordcloud <- generate_analytical_methods_wordcloud(data)
    # Encode each image as base64
    encode <- function(img) {
      base64encode(img)
    }
    response <- list(
      analytical_methods_wordcloud = encode(analytical_methods_wordcloud)
    )
    res$status <- 200
    return(response)
  }, error = function(e) {
    res$status <- 400
    return(list(error = e$message))
  })
}

#* Run pooled prevalence analysis by year on pathogen data
#* @post /pooled-prevalence-year-stats
#* @serializer json
function(req, res) {
  tryCatch({
    input <- fromJSON(req$postBody)
    if (!"Year" %in% colnames(input)) {
      stop("The input data must contain a 'Year' column.")
    }
    data <- as.data.frame(input)
    # Get both PNG and significance
    result <- pooled_prevalence_over_years(data)
    encode <- function(img) {
      base64encode(img)
    }
    response <- list(
      pool_prevalence_year = encode(result$binary),
      year_significance = result$significance
    )
    res$status <- 200
    return(response)
  }, error = function(e) {
    res$status <- 400
    return(list(error = e$message))
  })
}

#* Run pooled prevalence analysis by sampling stage on pathogen data
#* @post /pooled-prevalence-sampling-stage-stats
#* @serializer json
function(req, res) {
  tryCatch({
    input <- fromJSON(req$postBody)
    if (!"SamplingStage" %in% colnames(input)) {
      stop("The input data must contain a 'SamplingStage' column.")
    }
    data <- as.data.frame(input)
    # Get both PNG and significance
    result <- pooled_prevalence_by_sampling_stage(data)
    encode <- function(img) {
      base64encode(img)
    }
    response <- list(
      plot_data = result$plot_data,
      pool_prevalence_sampling_stage = encode(result$plot_image_binary)
    )
    res$status <- 200
    return(response)
  }, error = function(e) {
    res$status <- 400
    return(list(error = e$message))
  })
}

#* Run pooled prevalence analysis by pack status on pathogen data
#* @post /pooled-prevalence-pack-status-stats
#* @serializer json
function(req, res) {
  tryCatch({
    input <- fromJSON(req$postBody)
    if (!"PackStatus" %in% colnames(input)) {
      stop("The input data must contain a 'PackStatus' column.")
    }
    data <- as.data.frame(input)
    result <- pooled_prevalence_by_pack_status(data)
    encode <- function(img) {
      base64encode(img)
    }
    response <- list(
      plot_data = result$plot_data,
      pool_prevalence_pack_status = encode(result$plot_image_binary)
    )
    res$status <- 200
    return(response)
  }, error = function(e) {
    res$status <- 400
    return(list(error = e$message))
  })
}

#* Run pooled prevalence analysis by temperature of sampling on pathogen data
#* @post /pooled-prevalence-temperature-of-sampling-stats
#* @serializer json
function(req, res) {
  tryCatch({
    input <- fromJSON(req$postBody)
    if (!"TempRetail" %in% colnames(input)) {
      stop("The input data must contain a 'TempRetail' column.")
    }
    data <- as.data.frame(input)
    result <- pooled_prevalence_by_temperature_of_sampling(data)
    encode <- function(img) {
      base64encode(img)
    }
    response <- list(
      plot_data = result$plot_data,
      pool_prevalence_temperature_of_sampling = encode(result$plot_image_binary),
      predictions_na = result$predictions_na
    )
    res$status <- 200
    return(response)
  }, error = function(e) {
    res$status <- 400
    return(list(error = e$message))
  })
}

#* Run pooled prevalence analysis by ready to eat on pathogen data
#* @post /pooled-prevalence-ready-to-eat-stats
#* @serializer json
function(req, res) {
  tryCatch({
    input <- fromJSON(req$postBody)
    if (!"RTE" %in% colnames(input)) {
      stop("The input data must contain a 'RTE' column.")
    }
    data <- as.data.frame(input)
    result <- pooled_prevalence_by_ready_to_eat(data)
    encode <- function(img) {
      base64encode(img)
    }
    response <- list(
      plot_data = result$plot_data,
      pool_prevalence_ready_to_eat = encode(result$plot_image_binary),
      predictions_na = result$predictions_na
    )
    res$status <- 200
    return(response)
  }, error = function(e) {
    res$status <- 400
    return(list(error = e$message))
  })
}


#* Run pooled prevalence analysis by ready to eat on pathogen data
#* @post /pooled-prevalence-country-of-sampling-stats
#* @serializer json
function(req, res) {
  tryCatch({
    input <- fromJSON(req$postBody)
    if (!"CountrySampling" %in% colnames(input)) {
      stop("The input data must contain a 'CountrySampling' column.")
    }
    data <- as.data.frame(input)
    response <- pooled_prevalence_by_country_of_sampling(data)
    res$status <- 200
    return(response)
  }, error = function(e) {
    res$status <- 400
    return(list(error = e$message))
  })
}

#* Run pooled prevalence analysis by ready to eat on pathogen data
#* @post /multilevel-determine-applicable-variables
#* @serializer json
function(req, res) {
  tryCatch({
    input <- fromJSON(req$postBody)
    data <- as.data.frame(input$dataset)
    pathogen <- input$pathogen
    args <- list(
      dataset = data,
      pathogen = pathogen
    )
    response <- determine_applicable_variables(args)
    res$status <- 200
    return(response)
  }, error = function(e) {
    res$status <- 400
    return(list(error = e$message))
  })
}

#* Run multilevel meta-analysis by food subcategory
#* @post /multilevel-metadata-analysis-food-subcategory
#* @serializer json
function(req, res) {
  tryCatch({
    input <- fromJSON(req$postBody)
    if (!"SubCategory" %in% colnames(input)) {
      stop("The input data must contain a 'SubCategory' column.")
    }
    data <- as.data.frame(input)
    result <- multilevel_meta_analysis_by_food_subcategory(data)
    encode <- function(img) {
      base64encode(img)
    }
    response <- list(
      bar_plot = encode(result$bar_plot),
      ridge_plot = encode(result$ridge_plot),
      table_data = result$table_data,
      funnel_plot = encode(result$funnel_plot),
      publication_bias = result$publication_bias,
      ai_interpretation = result$ai_interpretation,
      n_subcategories = result$n_subcats
    )
    res$status <- 200
    return(response)
  }, error = function(e) {
    res$status <- 400
    return(list(error = e$message))
  })
}


#* Run multilevel meta-analysis by food class
#* @post /multilevel-metadata-analysis-food-class
#* @serializer json
function(req, res) {
  tryCatch({
    input <- fromJSON(req$postBody)
    if (!"FoodClass" %in% colnames(input)) {
      stop("The input data must contain a 'FoodClass' column.")
    }
    data <- as.data.frame(input)
    result <- multilevel_meta_analysis_by_food_class(data)
    encode <- function(img) {
      base64encode(img)
    }
    response <- list(
      bar_plot = encode(result$bar_plot),
      ridge_plot = encode(result$ridge_plot),
      table_data = result$table_data,
      funnel_plot = encode(result$funnel_plot),
      publication_bias = result$publication_bias,
      ai_interpretation = result$ai_interpretation,
      n_subcategories = result$n_subcats
    )
    res$status <- 200
    return(response)
  }, error = function(e) {
    res$status <- 400
    return(list(error = e$message))
  })
}


#* Run multilevel meta-analysis by food class
#* @post /multilevel-metadata-analysis-food-subclass
#* @serializer json
function(req, res) {
  tryCatch({
    input <- fromJSON(req$postBody)
    if (!"FoodSubClass" %in% colnames(input)) {
      stop("The input data must contain a 'FoodSubClass' column.")
    }
    data <- as.data.frame(input)
    result <- multilevel_meta_analysis_by_food_subclass(data)
    encode <- function(img) {
      base64encode(img)
    }
    response <- list(
      bar_plot = encode(result$bar_plot),
      ridge_plot = encode(result$ridge_plot),
      table_data = result$table_data,
      funnel_plot = encode(result$funnel_plot),
      publication_bias = result$publication_bias,
      ai_interpretation = result$ai_interpretation,
      n_subcategories = result$n_subcats
    )
    res$status <- 200
    return(response)
  }, error = function(e) {
    res$status <- 400
    return(list(error = e$message))
  })
}

#* Run multilevel meta-analysis by food class
#* @post /multilevel-metadata-analysis-food-class-specie
#* @serializer json
function(req, res) {
  tryCatch({
    input <- fromJSON(req$postBody)
    if (!"FoodClassSpecie" %in% colnames(input)) {
      stop("The input data must contain a 'FoodClassSpecie' column.")
    }
    data <- as.data.frame(input)
    result <- multilevel_meta_analysis_by_food_class_specie(data)
    encode <- function(img) {
      base64encode(img)
    }
    response <- list(
      bar_plot = encode(result$bar_plot),
      ridge_plot = encode(result$ridge_plot),
      table_data = result$table_data,
      funnel_plot = encode(result$funnel_plot),
      publication_bias = result$publication_bias,
      ai_interpretation = result$ai_interpretation,
      n_subcategories = result$n_subcats
    )
    res$status <- 200
    return(response)
  }, error = function(e) {
    res$status <- 400
    return(list(error = e$message))
  })
}


#* Run multilevel meta-analysis by organ sampled
#* @post /multilevel-metadata-analysis-organ-sampled
#* @serializer json
function(req, res) {
  tryCatch({
    input <- fromJSON(req$postBody)
    if (!"OrganSampled" %in% colnames(input)) {
      stop("The input data must contain a 'OrganSampled' column.")
    }
    data <- as.data.frame(input)
    result <- multilevel_meta_analysis_by_organ_sampled(data)
    encode <- function(img) {
      base64encode(img)
    }
    response <- list(
      bar_plot = encode(result$bar_plot),
      ridge_plot = encode(result$ridge_plot),
      table_data = result$table_data,
      funnel_plot = encode(result$funnel_plot),
      publication_bias = result$publication_bias,
      ai_interpretation = result$ai_interpretation,
      n_subcategories = result$n_subcats
    )
    res$status <- 200
    return(response)
  }, error = function(e) {
    res$status <- 400
    return(list(error = e$message))
  })
}

#* Run multilevel meta-analysis by essay detection method
#* @post /multilevel-metadata-analysis-essay-detection
#* @serializer json
function(req, res) {
  tryCatch({
    input <- fromJSON(req$postBody)
    if (!"Prevalence_EssayDetType" %in% colnames(input)) {
      stop("The input data must contain a 'EssayDetType' column.")
    }
    data <- as.data.frame(input)
    result <- multilevel_meta_analysis_by_essay_detection(data)
    encode <- function(img) {
      base64encode(img)
    }
    response <- list(
      bar_plot = encode(result$bar_plot),
      ridge_plot = encode(result$ridge_plot),
      table_data = result$table_data,
      funnel_plot = encode(result$funnel_plot),
      publication_bias = result$publication_bias,
      ai_interpretation = result$ai_interpretation,
      n_subcategories = result$n_subcats
    )
    res$status <- 200
    return(response)
  }, error = function(e) {
    res$status <- 400
    return(list(error = e$message))
  })
}

#* Run multilevel meta-analysis by mean concentration
#* @post /multilevel-metadata-analysis-mean-concentration
#* @serializer json
function(req, res) {
  tryCatch({
    input <- fromJSON(req$postBody)
    if (!"Count_MeanConcentration" %in% colnames(input)) {
      stop("The input data must contain a 'Count_MeanConcentration' column.")
    }
    data <- as.data.frame(input)
    result <- multilevel_meta_analysis_by_mean_concentration(data)
    response <- list(
      table_data = result$table_data,
      individual_counts_summary = result$individual_counts_summary,
      studies_ids = result$studies_ids,
      no_records = result$no_records,
      error = result$error
    )
    res$status <- 200
    return(response)
  }, error = function(e) {
    res$status <- 400
    return(list(error = e$message))
  })
}


#* Render a report based on provided Rmd template and report images/tables
#* @post /generate-report
#* @serializer contentType list(type="application/pdf")
function(req, res) {
  input <- fromJSON(req$postBody, simplifyVector = FALSE)
  if (!"report_rmd" %in% names(input) || !("report_images" %in% names(input)) || !("report_tables" %in% names(input))) {
    res$status <- 400
    return(list(error = "Input must contain 'report_rmd', 'report_images', and 'report_tables' fields."))
  }
  pdf_bytes <- render_report(input)
  res$status <- 200
  return(pdf_bytes)
}