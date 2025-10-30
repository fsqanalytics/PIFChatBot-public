#' Prepare virus pathogen data for analysis
#'
#' @param data Input data frame, expected to be from the Virus dataset.
#' @return Processed data frame ready for analysis.
#' @export
virus_data_prep <- function(data) {
    # Create debug log file
    debug_file <- file.path("logs", "api.log")
    cat("=== VIRUS DATA PREP ===\n", file = debug_file, append = TRUE)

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

    # Helper function to safely convert column types if they exist
    safe_convert <- function(col, fn) {
        if (col %in% names(data)) {
            data[[col]] <- fn(data[[col]])
        }
        return(data)
    }

    # Define columns to be converted to factor
    factor_cols <- c(
        "StudyID", "DurationSurvey", "Agent", "Genotype", "Subgenotype", "SubTypeNewGenogroup", "SubTypeNewGenotype",
        "SubTypeOldGenogroup", "SubTypeOldGenotype", "AgentLabel", "CountrySampling", "CountryOrigin", "Category",
        "SubCategory", "FoodClass", "FoodSubClass", "FoodClassSpecie", "OrganSampled", "Label", "RTE",
        "Prevalence_SampleWUnit", "Prevalence_EssayDetType", "Prevalence_EssayDet", "Prevalence_EssayDetTypeOther",
        "Prevalence_ImmunoClass", "Prevalence_ImmunoTechnique", "AreResultsExtrapolated", "AreResultsCorrected",
        "AreResultsGiven", "BiasPotential", "BiasType", "Reason", "Count_CountsUnit", "Count_EssayEnumType",
        "Count_EssayEnum", "EssayInfectivityType", "EssayInfectivityTypeClass", "EssayInfectivityTypeClass2",
        "EssayIdentificationType"
    )
    for (col in factor_cols) data <- safe_convert(col, as.factor)

    # Define columns to be converted to numeric
    numeric_cols <- c(
        "Year", "TotalUnitsTested", "Detected", "Prevalence_SampleWeightDet", "Count_SampleWeightEnum",
        "Count_Mean_i", "Count_Median_i", "Count_StandardDeviation", "Count_i_1", "Count_i_2",
        "Count_i_3", "Count_i_4", "Count_i_5", "Count_i_6", "Count_i_7",
        "Count_i_8", "Count_i_10", "Count_Max_i_1", "Count_Min_i_1", "TotalExam", "Infectivity"
    )
    for (col in numeric_cols) data <- safe_convert(col, as.numeric)

    # Special handling for factor columns that might have NAs, ensuring they exist
    na_factor_cols <- c("TempRetail", "PackStatus", "PackStatusType", "SamplingStage", "SamplingStage2")
    for (col in na_factor_cols) {
        if (col %in% names(data)) {
            data[[col]] <- as.factor(ifelse(is.na(data[[col]]), "NA", as.character(data[[col]])))
        } else {
            data[[col]] <- as.factor("NA") # Create the column if it doesn't exist
        }
    }

    # Compute prevalence and store
    data$Prevalence <- data$Detected / data$TotalUnitsTested

    # Delete records where Prevalence is NA (possible mistakes, empty spaces)
    data <- data[!is.na(data$Prevalence), ]

    # Prepare new variables for Meta-analysis
    data <- escalc("PLO", xi = Detected, ni = TotalUnitsTested,
                    data = data, add = 1/2, to = "only0", append = TRUE)

    # Manipulations to have SamplingStage and SamplingStage2 in one variable only "SamplingStage"
    data <- sqldf(c("DELETE from data 
                    WHERE SamplingStage2 = 'Farmed Commercial'", 
                    "SELECT * from data"))
    data$Stage <- data$SamplingStage2
    data <- sqldf(c("UPDATE data
                     SET Stage = 'Manufacturing'
                     WHERE SamplingStage = 'Manufacturing'", 
                     "SELECT * from main.data"))
    data$SamplingStage <- data$Stage

    # Manipulations to have PackStatus with only three classes
    data <- sqldf(c("UPDATE data SET PackStatus = 'Various' 
                    WHERE PackStatus IS NULL OR PackStatus = ''", 
                    "SELECT * from main.data"))

    # Manipulations to have TempRetail with only four classes
    data <- sqldf(c("UPDATE data 
                    SET TempRetail = 'Various' 
                    WHERE TempRetail IS NULL OR TempRetail = ''", 
                    "SELECT * from main.data"))

    # Manipulations to pass values of ImmunoClass to the empty cells of EssayDet
    if ("Prevalence_ImmunoClass" %in% names(data)) {
        cat("Merging ImmunoClass data into EssayDet column.\n", file = debug_file, append = TRUE)
        data <- sqldf(c("UPDATE data
                         SET Prevalence_EssayDet = Prevalence_ImmunoClass
                         WHERE Prevalence_EssayDet IS NULL OR Prevalence_EssayDet = ''", 
                         "SELECT * from main.data"))
    }
                         
    data <- sqldf(c("UPDATE data
                     SET Prevalence_EssayDet = 'Other'
                     WHERE Prevalence_EssayDet IS NULL OR Prevalence_EssayDet = ''", 
                     "SELECT * from main.data"))

    data <- droplevels(data)

    # List of columns to remove
    cols_to_remove <- c("InsertionDate", "UpdatedDate", "User", "Validated", 
                        "X__v", "X_id", "Stage")

    # Use any_of() to safely remove only the columns that exist
    data <- data %>% select(-any_of(cols_to_remove))

    cat("=== VIRUS DATA PREP COMPLETED SUCCESSFULLY ===\n", file = debug_file, append = TRUE)
    return(data)
}