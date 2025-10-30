#' Prepare bacteria pathogen data for analysis
#'
#' @param raw_data Input data frame
#' @return Processed data frame ready for analysis
#' @export
bacteria_data_prep <- function(data) {

  # Create debug log file
  debug_file <- file.path("logs", "api.log")
  cat("=== BACTERIA DATA PREP ===\n", file = debug_file, append = TRUE)
  # cat("Unnesting Prevalence and Count fields ...", class(data), "\n", file = debug_file, append = TRUE)

  # Check and unnest the Prevalence field if it exists
  if ("Prevalence" %in% names(data)) {
    # cat("Unnesting Prevalence column\n", file = debug_file, append = TRUE)
    data <- data %>% unnest_wider(Prevalence, names_sep = "_")
  }

  # Check and unnest the Count field if it exists
  if ("Count" %in% names(data)) {
    # cat("Unnesting Count column\n", file = debug_file, append = TRUE)
    data <- data %>% unnest_wider(Count, names_sep = "_")
  }

  # Debug: Save input structure
  # cat("Input class:", class(data), "\n", file = debug_file, append = TRUE)
  # cat("Input structure:\n", file = debug_file, append = TRUE)
  # capture.output(str(data), file = debug_file, append = TRUE)

  # Helper to safely convert if column exists
  safe_convert <- function(col, fn) {
    if (col %in% names(data)) {
      data[[col]] <<- fn(data[[col]])
    }
  }

  # List of columns to convert to factor
  factor_cols <- c(
    "StudyID", "DurationSurvey", "Agent", "CountrySampling", "CountryOrigin", "Category", "SubCategory",
    "FoodClass", "FoodSubClass", "FoodClassSpecie", "OrganSampled", "Label",
    "TempRetail", "RTE", "PackStatus", "PackStatusType", "SamplingStage", "SamplingStage2",
    "SampleWUnit", "Prevalence_EssayDet", "Prevalence_EssayDetType", "EssayEnum", "BiasPotential", "BiasType", "Reason"
  )

  # Convert those columns to factor
  for (col in factor_cols) {
    safe_convert(col, as.factor)
  }

  # List of numeric conversions (name in data → target column name)
  numeric_map <- list(
    Year = "Year",
    TotalUnitsTested = "TotalUnitsTested",
    NSamplesIsolated = "NSamplesIsolated",
    Prevalence_SampleWDet = "Prevalence_SampleWDet",
    Prevalence_DetecEnrichment = "Prevalence_DetecEnrichment",
    Count_LoQ = "Count_LoQ",
    Count_GreaterLoQ = "Count_GreaterLoQ",
    Count_LowerLoQ = "Count_LowerLoQ",
    Count_MeanConc = "Count_MeanConc",
    Count_Count_i_1 = "Count_Count1",
    Count_Count_i_2 = "Count_Count2",
    Count_Count_i_3 = "Count_Count3",
    Count_Count_i_4 = "Count_Count4",
    Count_Count_i_5 = "Count_Count5",
    Count_Count_i_6 = "Count_Count6",
    Count_Count_i_7 = "Count_Count7",
    Count_Count_i_8 = "Count_Count8",
    Count_Count_i_9 = "Count_Count9",
    Count_Max_i = "Count_Max"
  )

  # Apply numeric conversions
  for (col in names(numeric_map)) {
    if (col %in% names(data)) {
      data[[numeric_map[[col]]]] <- as.numeric(data[[col]])
    }
  }

  # cat("=== VARIABLES CONVERSION COMPLETED ===\n", file = debug_file, append = TRUE)
  # str(data)

  #Function to compute prevalence for all lines
  prevfunc <- function(TotalUnitsTested, Prevalence_DetecEnrichment, Count_GreaterLoQ){
    ifelse(is.na(Prevalence_DetecEnrichment), Count_GreaterLoQ / TotalUnitsTested, Prevalence_DetecEnrichment / TotalUnitsTested)
  }

  # Ensure Prevalence_DetecEnrichment exists, or create a placeholder vector of NAs
  if (!"Prevalence_DetecEnrichment" %in% names(data)) {
    Prevalence_DetecEnrichment <- rep(NA_real_, nrow(data))
  } else {
    Prevalence_DetecEnrichment <- data$Prevalence_DetecEnrichment
  }

  # Compute prevalence and store
  data$Prevalence <- prevfunc(
    data$TotalUnitsTested,
    Prevalence_DetecEnrichment,
    data$Count_GreaterLoQ
  )

  # Final structure
  # cat("=== FINAL STRUCTURE ===\n", file = debug_file, append = TRUE)
  # capture.output(str(data), file = debug_file, append = TRUE)

  # cat("=== PREVALENCE COMPUTED COMPLETED ===\n", file = debug_file, append = TRUE)

  # Delete records where Prevalence is NA (possible mistakes of old insertions)
  data = data[!is.na(data$Prevalence), ]

  # cat("=== PREVALENCE NA RECORDS DELETED ===\n", file = debug_file, append = TRUE)

  # Prepare new variables for Meta-analysis
  data$Positive <- round(data$Prevalence * data$TotalUnitsTested, 0)
  data <- escalc("PLO", xi=Positive, ni=TotalUnitsTested,
                 data=data, add = 1/2, to = "only0", append = TRUE)

  # Manipulations to have SamplingStage and SamplingStage2 in one variable only "SamplingStage"
  # delete Farmed Commercial (just in case)
  data <- sqldf(c("DELETE from data 
                  WHERE SamplingStage2 = 'Farmed Commercial'", 
                  "SELECT * from data"))
  # Create the stage variable
  data$Stage <- data$SamplingStage2
  data <- sqldf(c("UPDATE data
                   SET Stage = 'Manufacturing'
                   WHERE SamplingStage = 'Manufacturing'", "SELECT * FROM main.data"))
  data$SamplingStage <- data$Stage

# To handle both missing (NA) and empty ('') values
data <- sqldf(c("UPDATE data
                 SET PackStatus = 'Various'
                 WHERE PackStatus IS NULL OR PackStatus = ''",
                "SELECT * FROM main.data"))

  # To handle both missing (NA) and empty ('') values
  data <- sqldf(c("UPDATE data
                  SET TempRetail = 'Various'
                  WHERE TempRetail IS NULL OR TempRetail = ''",
                 "SELECT * FROM main.data"))

  data=droplevels(data)

  # List of columns to remove
  cols_to_remove <- c("InsertionDate", "UpdatedDate", "User", "Validated", 
                      "X__v", "X_id", "Stage")

  # Use any_of() to safely remove only the columns that exist
  data <- data %>% select(-any_of(cols_to_remove))

  cat("=== BACTERIA DATA PREP COMPLETED ===\n", file = debug_file, append = TRUE)
  return(data)
}
