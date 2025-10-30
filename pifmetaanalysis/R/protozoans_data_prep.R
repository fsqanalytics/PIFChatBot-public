#' Prepare protozoans pathogen data for analysis
#'
#' @param raw_data Input data frame
#' @return Processed data frame ready for analysis
#' @export
protozoans_data_prep <- function(data) {
    # Create debug log file
    debug_file <- file.path("logs", "api.log")
    cat("=== PROTOZOANS DATA PREP ===\n", file = debug_file, append = TRUE)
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

    # Helper to safely convert factors/numerics
    safe_convert <- function(col, fn) {
        if (col %in% names(data)) {
            # Use environment of the function, not global assignment `<<-`
            data[[col]] <- fn(data[[col]])
        }
        return(data)
    }

    # Convert columns to factor
    factor_cols <- c(
        "StudyID", "DurationSurvey", "Agent", "Specie", "SubTypeNew", "SubTypeOld", "AgentLabel", "SubTypeClass",
        "CountrySampling", "CountryOrigin", "Category", "SubCategory", "FoodClass", "FoodSubClass", "FoodClassSpecie",
        "OrganSampled", "Label", "TempRetail", "RTE", "PackStatus", "PackStatusType", "SamplingStage", "SamplingStage2",
        "AgentUnit", "SampleWUnit", "Basis", "EssayDetType", "EssayDet", "EssayDetClass", "EssayDetTypeOther",
        "BiasPotential", "BiasType", "Reason", "CountsUnit", "EssayEnumType", "EssayEnum", "EssayEnumClass",
        "EssaySamplePrep", "EssaySamplePrepOther", "EssayInfectivityType", "EssayInfectivityTypeClass",
        "EssayInfectivityTypeClass2", "EssayIdentificationType", "EssayIdentificationTypeClass", "EssayIdentificationTypeClass2"
    )
    for (col in factor_cols) data <- safe_convert(col, as.factor)

    # Convert columns to numeric
    numeric_cols <- c(
        "Year", "Recovery", "TotalUnitsTested", "Prevalence_SampleWeightDet", "Prevalence_Detected",
        "Count_SampleWeightEnum", "Count_NSamplesEnum", "Count_MeanConcentration", "Count_MedianConcentration",
        "Count_StandardDeviation", "Count_i_1", "Count_i_2", "Count_i_3", "Count_i_4",
        "Count_i_5", "Count_i_6", "Count_i_7", "Count_i_8", "Count_i_9",
        "Count_Max_i_1", "Count_Min_i_1", "TotalExam", "Infectivity"
    )
    for (col in numeric_cols) data <- safe_convert(col, as.numeric)

    # Special conversions for factors, handling NAs
    if ("TempRetail" %in% names(data)) {
        data$TempRetail <- as.factor(ifelse(is.na(data$TempRetail), "NA", as.character(data$TempRetail)))
    } else {
        data$TempRetail <- as.factor("NA")
    }

    if ("PackStatus" %in% names(data)) {
        data$PackStatus <- as.factor(ifelse(is.na(data$PackStatus), "NA", as.character(data$PackStatus)))
    } else {
        data$PackStatus <- as.factor("NA")
    }

    if ("PackStatusType" %in% names(data)) {
        data$PackStatusType <- as.factor(ifelse(is.na(data$PackStatusType), "NA", as.character(data$PackStatusType)))
    } else {
        data$PackStatusType <- as.factor("NA")
    }

    if ("SamplingStage" %in% names(data)) {
        data$SamplingStage <- as.factor(ifelse(is.na(data$SamplingStage), "NA", as.character(data$SamplingStage)))
    } else {
        data$SamplingStage <- as.factor("NA")
    }

    if ("SamplingStage2" %in% names(data)) {
        data$SamplingStage2 <- as.factor(ifelse(is.na(data$SamplingStage2), "NA", as.character(data$SamplingStage2)))
    } else {
        data$SamplingStage2 <- as.factor("NA")
    }

    # Compute prevalence and store
    data$Prevalence <- data$Prevalence_Detected/data$TotalUnitsTested

    # Delete records where Prevalence is NA (possible mistakes of old insertions)
    data = data[!is.na(data$Prevalence), ]

    # Prepare new variables for Meta-analysis
    data$Positive <- round(data$Prevalence*data$TotalUnitsTested,0)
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
                    WHERE SamplingStage = 'Manufacturing'", 
                    "SELECT * FROM main.data"))
    data$SamplingStage <- data$Stage

    # Manipulations to have PackStatus with only three classes
    #table(data$PackStatus)
    data <- sqldf(c("UPDATE data
                    SET PackStatus = 'Various'
                    WHERE PackStatus = ''", 
                    "SELECT * FROM main.data"))

    # Manipulations to have TempRetail with only four classes
    #table(data$TempRetail)
    data <- sqldf(c("UPDATE data
                    SET TempRetail = 'Various'
                    WHERE TempRetail = ''", 
                    "SELECT * FROM main.data"))

    data=droplevels(data)

    # List of columns to remove
    cols_to_remove <- c("InsertionDate", "UpdatedDate", "User", "Validated", 
                        "X__v", "X_id", "Stage")

    # Use any_of() to safely remove only the columns that exist
    data <- data %>% select(-any_of(cols_to_remove))

    cat("=== PROTOZOANS DATA PREP COMPLETED SUCCESSFULLY ===\n", file = debug_file, append = TRUE)
    return(data)
}