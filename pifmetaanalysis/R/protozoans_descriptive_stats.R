#' Generate descriptive statistics for protozoans data
#' @param data A data frame containing protozoans analysis data
#' @return A list containing various descriptive statistics
#' @export
protozoans_generate_descriptive_stats <- function(data) {
  debug_file <- file.path("logs", "api.log")
  cat("=== PROTOZOANS DESCRIPTIVE STATISTICS ===\n", file = debug_file, append = TRUE)

  results <- list()
  
  # Category counts, handling missing columns robustly
  safe_table <- function(column) {
    if (column %in% names(data)) as.list(table(data[[column]])) else list()
  }

  # Study information
  results$n_studies <- length(unique(data$StudyID))
  results$study_ids <- unique(data$StudyID)

  results$country_sampling <- safe_table("CountrySampling")
  results$rte_status       <- safe_table("RTE")
  results$sampling_stage   <- safe_table("SamplingStage")
  results$pack_status      <- safe_table("PackStatus")
  results$temp_retail      <- safe_table("TempRetail")

  # Fill in expected RTE levels if missing
  if (!("Yes" %in% names(results$rte_status))) results$rte_status$Yes <- 0
  if (!("No"  %in% names(results$rte_status))) results$rte_status$No  <- 0

  # Year range
  if ("Year" %in% names(data)) {
    y_range <- range(data$Year, na.rm = TRUE)
    if (all(is.infinite(y_range))) y_range <- c(NA, NA)
    results$year_range <- y_range
  } else {
    results$year_range <- c(NA, NA)
  }

  # Data quality metrics
  results$n_concentration_data <- sum(!is.na(data$Count_MeanConcentration) & data$Count_MeanConcentration != "")

  # Bias analysis
  if ("BiasPotential" %in% names(data)) {
    bias_data <- subset(data, BiasPotential == "1")
    bias_data <- droplevels(bias_data)
    results$n_biased_entries <- nrow(bias_data)
    results$n_biased_studies <- length(unique(bias_data$StudyID))
    results$biased_study_ids <- unique(bias_data$StudyID)
    results$biased_study_counts <- as.list(table(bias_data$StudyID))
    
    # Bias type
    if ("BiasType" %in% names(bias_data) && nrow(bias_data) > 0) {
      
      # Replace empty strings with 'Not assigned'
      bias_data$BiasType[is.na(bias_data$BiasType) | bias_data$BiasType == ""] <- "Not assigned"
      
      bias_object <- data.frame(table(bias_data$BiasType))
      
      if (nrow(bias_object) == 0) {
        results$bias_type_summary <- "Type of bias were not assigned"
      } else {
        # Create a vector of strings
        summary_lines <- paste(bias_object$Freq, "record(s)", "was/were assigned", bias_object$Var1)
        # Collapse the vector into a single string
        results$bias_type_summary <- paste(summary_lines, collapse = "; ")
      }
    } else {
      # Handle case where BiasType column doesn't exist or no biased entries
      results$bias_type_summary <- "Type of bias were not assigned"
    }
  } else {
    results$n_biased_entries <- 0
    results$n_biased_studies <- 0
    results$biased_study_ids <- character(0)
    results$biased_study_counts <- list()
    results$bias_type_summary <- "Type of bias were not assigned"
  }

  # Add metadata
  results$metadata <- list(
    timestamp = as.character(Sys.time()),
    records_processed = nrow(data)
  )

  cat("=== PROTOZOANS DESCRIPTIVE STATISTICS END ===\n", file = debug_file, append = TRUE)
  return(results)
}