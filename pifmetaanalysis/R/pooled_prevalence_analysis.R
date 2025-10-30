#' Exploring effects of food characteristics on pooled prevalence

#### function for meta-analysis
PAStransf <- function(x){
  result <- exp(x)/(1+exp(x))
  result
}

# Helper function to safely run rma.mv
safe_rma <- function(data) {
  tryCatch(
    suppressWarnings(
      rma.mv(yi, vi, method = "ML", data = data, random = list(~1|StudyID))
    ),
    error = function(e) NULL
  )
}

# Helper function to safely run predict
safe_predict <- function(meta) {
  tryCatch(
    suppressWarnings(
      predict(meta, transf = PAStransf, digits = 4)
    ),
    error = function(e) NULL
  )
}


#' Exploring pooled (meta-analysed) prevalence along the years
#' @param data Data frame with a 'Label' column
#' @return list with: binary PNG (raw) and significance statement (string)
pooled_prevalence_over_years <- function(data) {
  debug_file <- file.path("logs", "api.log")
  cat("=== EXPLORING EFFECTS OF FOOD CHARACTERISTICS ON POOLED PREVALENCE ALONG THE YEARS ===\n", file = debug_file, append = TRUE)

  dataYear <- subset(data, Year != "")

  years_present <- unique(dataYear$Year)
  if (length(years_present) < 2) {
    signif_statement <- "Error: not enough years in data to estimate pooled prevalence by year."
    return(list(binary = NULL, significance = signif_statement))
  }

  meta1Year <- rma.mv(yi, vi,
                      mod=~factor(Year)-1,
                      random = list(~1|StudyID),
                      data=dataYear, method="ML")

  preds <- predict(meta1Year, transf = PAStransf, digits = 2)
  wi <- 1/sqrt(data$vi)
  size <- 1.8 + 3 * (wi - min(wi))/(max(wi) - min(wi))
  minYear=min(dataYear$Year)
  maxYear=max(dataYear$Year)

  tmp <- tempfile(fileext = ".png")
  png(tmp, width = 800, height = 600, res = 100)
  plot(dataYear$Year, preds$pred, pch = 1, cex = size,
       xlab = "Starting year of sampling",
       ylab = "Pooled prevalence", xlim=c(minYear-1, maxYear+1))
  dev.off()

  meta2Year <- rma.mv(yi, vi,
                      mod=~as.numeric(Year),
                      random = list(~Year|StudyID),
                      data=dataYear, method="ML")

  pval <- meta2Year$pval[nrow(meta2Year$b)]
  signif_statement <- ifelse(
      !is.na(pval) && pval < 0.05,
      # paste("The pooled prevalence analysis shows that there is evidence of the effect of year on pooled occurrences at P =", round(pval, 5)),
        paste("The p-value of ", round(pval, 5), " indicates that there is evidence of a significant effect of time on the pooled prevalences."),
      if (!is.na(pval))
        # paste("The pooled prevalence analysis shows that there is no significant evidence of an effect of year on pooled occurrences at P =", round(pval, 5))
        paste("The p-value of ", round(pval, 5), " indicates that there is no evidence of a significant effect of time on the pooled prevalences.")
      else
        "could not estimate significance of year effect (possibly due to insufficient data)."
    )

  cat("=== EXPLORING EFFECTS OF FOOD CHARACTERISTICS ON POOLED PREVALENCE ALONG THE YEARS END ===\n", file = debug_file, append = TRUE)
  img_bin <- readBin(tmp, "raw", file.info(tmp)$size)
  list(binary = img_bin, significance = signif_statement)
}


#' Generate a forest plot and return its data in a structured format.
#'
#' @param data Data frame with a 'SamplingStage' column
#' @return A list containing plot metadata, machine-readable plot data,
#'         and the binary image of the forest plot.
pooled_prevalence_by_sampling_stage <- function(data) {
  debug_file <- file.path("logs", "api.log")
  cat("=== POOLED PREVALENCE BY SAMPLING STAGE ===\n", file = debug_file, append = TRUE)

  if (!"SamplingStage" %in% names(data)) data$SamplingStage <- NA_character_

  stages <- c("Farm", "Manufacturing", "Storage", "Retail", "Restaurant", "Harvesting (Shellfish)")
  meta_list <- list()
  preds_list <- list()

  for (stage in stages) {
    subset_data <- data[!is.na(data$SamplingStage) & data$SamplingStage == stage, ]
    meta <- if (nrow(subset_data) > 0) safe_rma(subset_data) else NULL
    meta_list[[stage]] <- meta
    preds_list[[stage]] <- if (!is.null(meta)) safe_predict(meta) else NULL
  }

  tmp <- tempfile(fileext = ".png")
  png(tmp, width = 800, height = 400, res = 100)

  pred_x <- sapply(stages, function(s) if (!is.null(preds_list[[s]])) preds_list[[s]]$pred else NA)
  ci_lb <- sapply(stages, function(s) if (!is.null(preds_list[[s]])) preds_list[[s]]$ci.lb else NA)
  ci_ub <- sapply(stages, function(s) if (!is.null(preds_list[[s]])) preds_list[[s]]$ci.ub else NA)
  slabs <- sapply(stages, function(s) {
    meta <- meta_list[[s]]
    paste(s, ",", if (!is.null(meta)) meta$s.nlevels else NA, ",", if (!is.null(meta)) meta$k else NA)
  })

  if (!any(is.finite(pred_x))) {
    return(list(
      binary = NULL,
      predictions_na = "Error: no data available for any Sampling Stage group.",
      table = NULL
    ))
  }

  forest(
    x = pred_x,
    ci.lb = ci_lb,
    ci.ub = ci_ub,
    slab = slabs,
    annotate = TRUE, showweights = FALSE, digits = 3, cex.lab = 1.0, pch = 0,
    xlab = "Pooled prevalence by sampling stage", psize = 1.2,
    refline = NA,
    header = c("Type, no. studies, no. records", "Pooled prevalence [95% CI]")
  )
  dev.off()

  img_bin <- readBin(tmp, "raw", file.info(tmp)$size)
  unlink(tmp)

  # Create structured table for AI interpretation
  results_df <- data.frame(
    Stage = stages,
    PooledPrevalence = round(pred_x, 3),
    CI_Lower = round(ci_lb, 3),
    CI_Upper = round(ci_ub, 3),
    Studies = sapply(stages, function(s) if (!is.null(meta_list[[s]])) meta_list[[s]]$s.nlevels else NA),
    Records = sapply(stages, function(s) if (!is.null(meta_list[[s]])) meta_list[[s]]$k else NA),
    stringsAsFactors = FALSE
  )

  cat("=== POOLED PREVALENCE BY SAMPLING STAGE END ===\n", file = debug_file, append = TRUE)
  return(list(
    plot_data = list(
      metadata = list(
        plot_title = "Pooled Prevalence by Sampling Stage",
        x_axis_label = "Pooled prevalence by sampling stage",
        y_axis_label = "Type, no. studies, no. records"
      ),
      table = results_df
    ),
    plot_image_binary = img_bin
  ))
}


#' Exploring pooled (meta-analysed) prevalence by pack status with structured output.
#'
#' @param data A data frame with a 'PackStatus' column.
#' @return A list containing plot metadata, machine-readable plot data,
#'         and the binary image of the forest plot.
pooled_prevalence_by_pack_status <- function(data) {
  debug_file <- file.path("logs", "api.log")
  cat("=== POOLED PREVALENCE BY PACK STATUS ===\n", file = debug_file, append = TRUE)

  # Ensure PackStatus is always present
  statuses <- c("Packed", "Unpacked", "Various")
  meta_list <- list()
  preds_list <- list()

  for (status in statuses) {
    subset_data <- data[!is.na(data$PackStatus) & data$PackStatus == status, ]
    meta <- if (nrow(subset_data) > 0) safe_rma(subset_data) else NULL
    meta_list[[status]] <- meta
    preds_list[[status]] <- if (!is.null(meta)) safe_predict(meta) else NULL
  }

  pred_x <- sapply(statuses, function(s) if (!is.null(preds_list[[s]])) preds_list[[s]]$pred else NA)
  ci_lb <- sapply(statuses, function(s) if (!is.null(preds_list[[s]])) preds_list[[s]]$ci.lb else NA)
  ci_ub <- sapply(statuses, function(s) if (!is.null(preds_list[[s]])) preds_list[[s]]$ci.ub else NA)
  slabs <- sapply(statuses, function(s) {
    meta <- meta_list[[s]]
    label <- switch(s, Packed = "Packed", Unpacked = "Unpacked", Various = "Various or NS")
    paste(label, ",", if (!is.null(meta)) meta$s.nlevels else NA, ",", if (!is.null(meta)) meta$k else NA)
  })

  # Only plot if at least one finite prediction exists
  if (!any(is.finite(pred_x))) {
    return(list(binary = NULL, predictions_na = "Error: No data available for any Pack Status group."))
  }

  # Create the plot in a temporary file
  tmp <- tempfile(fileext = ".png")
  png(tmp, width = 800, height = 400, res = 100)
  
  # Use the plot_data data frame to generate the forest plot
  forest(
    x = pred_x,
    ci.lb = ci_lb,
    ci.ub = ci_ub,
    slab = slabs,
    annotate = TRUE, showweights = FALSE, digits = 3, cex.lab = 1.0, pch = 0,
    xlab = "Pooled prevalence by pack status", psize = 1.2,
    refline = NA,
    header = c("Type, no. studies, no. records", "Pooled prevalence [95% CI]")
  )
  dev.off()

  # Read the binary image data
  img_bin <- readBin(tmp, "raw", file.info(tmp)$size)
  unlink(tmp) # Clean up the temporary file

  # Create structured table for AI interpretation
  results_df <- data.frame(
    Stage = statuses,
    PooledPrevalence = round(pred_x, 3),
    CI_Lower = round(ci_lb, 3),
    CI_Upper = round(ci_ub, 3),
    Studies = sapply(statuses, function(s) if (!is.null(meta_list[[s]])) meta_list[[s]]$s.nlevels else NA),
    Records = sapply(statuses, function(s) if (!is.null(meta_list[[s]])) meta_list[[s]]$k else NA),
    stringsAsFactors = FALSE
  )
  
  cat("=== POOLED PREVALENCE BY PACK STATUS END ===\n", file = debug_file, append = TRUE)
  return(list(
    plot_data = list(
      metadata = list(
        plot_title = "Pooled Prevalence by Pack Status",
        x_axis_label = "Pooled prevalence by pack status",
        y_axis_label = "Type, no. studies, no. records"
      ),
      table = results_df
    ),
    plot_image_binary = img_bin
  ))
}


#' Exploring pooled (meta-analysed) prevalence by temperature of sampling
#' @param data Data frame with a 'TempRetail' column
#' @return binary PNG
pooled_prevalence_by_temperature_of_sampling <- function(data) {
  debug_file <- file.path("logs", "api.log")
  cat("=== POOLED PREVALENCE BY TEMPERATURE OF SAMPLING ===\n", file = debug_file, append = TRUE)
  
  # Ensure TempRetail is always present and not NA (R NA, not "NA" string)
  temps <- c("Ambient", "Chill", "Frozen", "Various")
  meta_list <- list()
  preds_list <- list()

  for (temp in temps) {
    subset_data <- data[!is.na(data$TempRetail) & data$TempRetail == temp, ]
    meta <- if (nrow(subset_data) > 0) safe_rma(subset_data) else NULL
    meta_list[[temp]] <- meta
    preds_list[[temp]] <- if (!is.null(meta)) safe_predict(meta) else NULL
  }
  
  tmp <- tempfile(fileext = ".png")
  png(tmp, width = 800, height = 400, res = 100)
  
  pred_x <- sapply(temps, function(t) if (!is.null(preds_list[[t]])) preds_list[[t]]$pred else NA)
  ci_lb <- sapply(temps, function(t) if (!is.null(preds_list[[t]])) preds_list[[t]]$ci.lb else NA)
  ci_ub <- sapply(temps, function(t) if (!is.null(preds_list[[t]])) preds_list[[t]]$ci.ub else NA)
  slabs <- sapply(temps, function(t) {
    meta <- meta_list[[t]]
    label <- switch(t, Ambient = "Ambient", Chill = "Chilled", Frozen = "Frozen", Various = "Various or NS")
    paste(label, ",", if (!is.null(meta)) meta$s.nlevels else NA, ",", if (!is.null(meta)) meta$k else NA)
  })
  
  if (!any(is.finite(pred_x))) {
    return(list(binary = NULL, predictions_na = "Error: No data available for any Temperature of Sampling group."))
  }
  
  forest(
    x = pred_x,
    ci.lb = ci_lb,
    ci.ub = ci_ub,
    slab = slabs,
    annotate = TRUE, showweights = FALSE, digits = 3, cex.lab = 1.0, pch = 0,
    xlab = "Pooled prevalence by temperature class at sampling", psize = 1.2,
    refline = NA,
    header = c("Type, no. studies, no. records", "Pooled prevalence [95% CI]")
  )
  dev.off()
  
  img_bin <- readBin(tmp, "raw", file.info(tmp)$size)
  unlink(tmp) # Clean up the temporary file

  # Create structured table for AI interpretation
  results_df <- data.frame(
    Stage = temps,
    PooledPrevalence = round(pred_x, 3),
    CI_Lower = round(ci_lb, 3),
    CI_Upper = round(ci_ub, 3),
    Studies = sapply(temps, function(s) if (!is.null(meta_list[[s]])) meta_list[[s]]$s.nlevels else NA),
    Records = sapply(temps, function(s) if (!is.null(meta_list[[s]])) meta_list[[s]]$k else NA),
    stringsAsFactors = FALSE
  )

  cat("=== POOLED PREVALENCE BY TEMPERATURE OF SAMPLING END ===\n", file = debug_file, append = TRUE)
  return(list(
    plot_data = list(
      metadata = list(
        plot_title = "Pooled Prevalence by Temperature of Sampling",
        x_axis_label = "Pooled prevalence by temperature class at sampling",
        y_axis_label = "Type, no. studies, no. records"
      ),
      table = results_df
    ),
    plot_image_binary = img_bin,
    predictions_na = NULL
  ))
}


#' Exploring pooled (meta-analysed) prevalence by RTE status
#' @param data Data frame with a 'RTE' column
#' @return binary PNG
pooled_prevalence_by_ready_to_eat <- function(data) {
  debug_file <- file.path("logs", "api.log")
  cat("=== EXPLORING EFFECTS OF FOOD CHARACTERISTICS ON POOLED PREVALENCE BY READY TO EAT ===\n", file = debug_file, append = TRUE)

  # Ensure RTE is always present and not NA (R NA, not "NA" string)
  statuses <- c("Yes", "No")
  meta_list <- list()
  preds_list <- list()

  for (status in statuses) {
    subset_data <- data[!is.na(data$RTE) & data$RTE == status, ]
    meta <- if (nrow(subset_data) > 0) safe_rma(subset_data) else NULL
    meta_list[[status]] <- meta
    preds_list[[status]] <- if (!is.null(meta)) safe_predict(meta) else NULL
  }

  tmp <- tempfile(fileext = ".png")
  png(tmp, width = 800, height = 400, res = 100)

  pred_x <- sapply(statuses, function(s) if (!is.null(preds_list[[s]])) preds_list[[s]]$pred else NA)
  ci_lb <- sapply(statuses, function(s) if (!is.null(preds_list[[s]])) preds_list[[s]]$ci.lb else NA)
  ci_ub <- sapply(statuses, function(s) if (!is.null(preds_list[[s]])) preds_list[[s]]$ci.ub else NA)
  slabs <- sapply(statuses, function(s) {
    meta <- meta_list[[s]]
    label <- switch(s, Yes = "RTE", No = "Non-RTE")
    paste(label, ",", if (!is.null(meta)) meta$s.nlevels else NA, ",", if (!is.null(meta)) meta$k else NA)
  })

  if (!any(is.finite(pred_x))) {
    return(list(binary = NULL, predictions_na = "Error: No data available for any Ready-to-Eat group."))
  }

  forest(
    x = pred_x,
    ci.lb = ci_lb,
    ci.ub = ci_ub,
    slab = slabs,
    annotate = TRUE, showweights = FALSE, digits = 3, cex.lab = 1.0, pch = 0,
    xlab = "Pooled prevalence by ready-to-eat status", psize = 1.2,
    refline = NA,
    header = c("Type, no. studies, no. records", "Pooled prevalence [95% CI]")
  )
  dev.off()

  img_bin <- readBin(tmp, "raw", file.info(tmp)$size)
  unlink(tmp) # Clean up the temporary file

  # Create structured table for AI interpretation
  results_df <- data.frame(
    Stage = statuses,
    PooledPrevalence = round(pred_x, 3),
    CI_Lower = round(ci_lb, 3),
    CI_Upper = round(ci_ub, 3),
    Studies = sapply(statuses, function(s) if (!is.null(meta_list[[s]])) meta_list[[s]]$s.nlevels else NA),
    Records = sapply(statuses, function(s) if (!is.null(meta_list[[s]])) meta_list[[s]]$k else NA),
    stringsAsFactors = FALSE
  )

  cat("=== POOLED PREVALENCE BY READY TO EAT END ===\n", file = debug_file, append = TRUE)
  return(list(
    plot_data = list(
      metadata = list(
        plot_title = "Pooled Prevalence by Ready-to-Eat Status",
        x_axis_label = "Pooled prevalence by ready-to-eat status",
        y_axis_label = "Type, no. studies, no. records"
      ),
      table = results_df
    ),
    plot_image_binary = img_bin,
    predictions_na = NULL
  ))
}


#' Forest plot: pooled (meta-analysed) prevalence by Country of Sampling
#' @param data Data frame with a 'CountrySampling' column, and required meta-analysis columns
#' @return list(summary_table = dataframe of results)
pooled_prevalence_by_country_of_sampling <- function(data) {
  debug_file <- file.path("logs", "api.log")
  cat(paste("UTC Time:", format(Sys.time(), tz="UTC")), "\n", file = debug_file, append = TRUE)
  cat("=== POOLED PREVALENCE BY COUNTRY OF SAMPLING START ===\n", file = debug_file, append = TRUE)

  # Data Cleaning
  dataSource <- subset(data, 
                       !is.na(CountrySampling) & CountrySampling != "" &
                       !is.na(yi) & is.finite(yi) &
                       !is.na(vi) & is.finite(vi) & vi > 0)
  
  if (nrow(dataSource) == 0) {
    cat("Error: no valid data after initial cleaning.\n", file = debug_file, append = TRUE)
    return(list(summary_table = data.frame()))
  }

  # Identify countries with more than one record
  country_counts <- table(dataSource$CountrySampling)
  countries_to_process <- names(country_counts[country_counts > 1])
  
  if (length(countries_to_process) == 0) {
    cat("Error: no countries have more than one record. Cannot perform meta-analysis.\n", file = debug_file, append = TRUE)
    return(list(summary_table = data.frame()))
  }
  
  cat(paste("Found", length(countries_to_process), "countries to process:", paste(countries_to_process, collapse=", "), "\n"), file = debug_file, append = TRUE)

  results_list <- list()

  for (country in countries_to_process) {
    cat(paste("Processing country:", country, "\n"), file = debug_file, append = TRUE)
    
    country_data <- subset(dataSource, CountrySampling == country)
    
    # Run a separate meta-analysis for each country
    meta_result <- tryCatch({
      rma.uni(yi, vi, data = country_data, method = "REML")
    }, error = function(e) {
      cat(paste("  -> ERROR for", country, ":", e$message, "\n"), file = debug_file, append = TRUE)
      return(NULL) # Return NULL if analysis for this country fails
    })
    
    # If the analysis was successful, store the results
    if (!is.null(meta_result)) {
      results_list[[country]] <- data.frame(
        `Country of sampling` = country,
        `Pooled prevalence` = round(PAStransf(meta_result$b), 3),
        `95% CI lower` = round(PAStransf(meta_result$ci.lb), 3),
        `95% CI upper` = round(PAStransf(meta_result$ci.ub), 3),
        `p-value` = round(meta_result$pval, 4),
        `no. records` = data.frame(table(country_data$CountrySampling))$Freq,
        stringsAsFactors = FALSE,
        check.names = FALSE
      )
      cat(paste("  -> SUCCESS for", country, "with", data.frame(table(country_data$CountrySampling))$Freq, "records.\n"), file = debug_file, append = TRUE)
    }
  }

  # Combine results from the list into a single data frame
  if (length(results_list) == 0) {
    cat("Error: no country produced a valid meta-analysis result.\n", file = debug_file, append = TRUE)
    return(list(summary_table = data.frame()))
  }
  
  final_results <- do.call(rbind, results_list)
  rownames(final_results) <- NULL

  cat("=== POOLED PREVALENCE BY COUNTRY OF SAMPLING END ===\n", file = debug_file, append = TRUE)

  table_data <- list(
    metadata = list(
      table_title = "Pooled prevalence by country of sampling",
      columns = c("Country of sampling", "Pooled prevalence", "95% CI lower", "95% CI upper", "p-value", "no. records")
    ),
    table = final_results
  )

  return(table_data)
}