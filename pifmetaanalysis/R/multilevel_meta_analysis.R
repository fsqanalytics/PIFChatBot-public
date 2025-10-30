#' Multilevel Meta-Analysis in Relation to the Food Categorisation System

#### function for meta-analysis
PAStransf <- function(x){
  result <- exp(x)/(1+exp(x))
  result
}

#' Determination of the variables applicable to multilevel meta-analysis
#' @param data frame with the following columns: SubCategory, FoodClass, FoodSubClass, FoodClassSpecie, OrganSampled, Category
#' @return list with the applicable variables for multilevel meta-analysis
determine_applicable_variables <- function(args) {
    SubCategoryAnalysis = ifelse(length(unique(args$dataset$SubCategory[!is.na(args$dataset$SubCategory)])) > 1,
        TRUE,
        FALSE)

    FoodClassAnalysis = ifelse(length(unique(args$dataset$FoodClass[!is.na(args$dataset$FoodClass)])) > 1,
        TRUE,
        FALSE)

    FoodSubClassAnalysis = ifelse(length(unique(args$dataset$FoodSubClass[!is.na(args$dataset$FoodSubClass)])) > 1,
        TRUE,
        FALSE)

    FoodClassSpecieAnalysis = FALSE
    if (args$dataset$Category[1]=="Milk and milk products (dairy)" | args$dataset$Category[1]=="Meat and meat products" ) {
        FoodClassSpecieAnalysis = ifelse(length(unique(args$dataset$FoodClassSpecie[!is.na(args$dataset$FoodClassSpecie)])) > 1,
            TRUE,
            FALSE)
    } else {
        FoodClassSpecieAnalysis = FALSE
    }

    OrganSampledAnalysis = FALSE
    if (args$dataset$Category[1]=="Aquatic based food" | args$dataset$Category[1]=="Meat and meat products" ) {
        OrganSampledAnalysis = ifelse(length(unique(args$dataset$OrganSampled[!is.na(args$dataset$OrganSampled)])) > 1,
            TRUE,
            FALSE)
    } else {
        OrganSampledAnalysis = FALSE
    }

    EssayTypeAnalysis = FALSE
    if (args$pathogen == "Protozoans" | args$pathogen == "Virus") {
      EssayTypeAnalysis = ifelse(length(unique(args$dataset$Prevalence_EssayDet[!is.na(args$dataset$Prevalence_EssayDet)])) > 1,
              TRUE,
              FALSE)
    }

    CountsAnalysis = ifelse(length(unique(args$dataset$Count_MeanConcentration[!is.na(args$dataset$Count_MeanConcentration)])) > 2,
        TRUE,
        FALSE)

    metadata_chat_states <- c()
    if (SubCategoryAnalysis) {
        metadata_chat_states <- c(metadata_chat_states, "METADATA_ANALYSIS_FOOD_SUBCATEGORY")
    }
    if (FoodClassAnalysis) {
        metadata_chat_states <- c(metadata_chat_states, "METADATA_ANALYSIS_FOOD_CLASS")
    }
    if (FoodSubClassAnalysis) {
        metadata_chat_states <- c(metadata_chat_states, "METADATA_ANALYSIS_FOOD_SUBCLASS")
    }
    if (FoodClassSpecieAnalysis) {
        metadata_chat_states <- c(metadata_chat_states, "METADATA_ANALYSIS_FOOD_CLASS_SPECIE")
    }
    if (OrganSampledAnalysis) {
        metadata_chat_states <- c(metadata_chat_states, "METADATA_ANALYSIS_ORGAN_SAMPLED")
    }
    if (EssayTypeAnalysis) {
        metadata_chat_states <- c(metadata_chat_states, "METADATA_ANALYSIS_ESSAY_DETECTION")
    }
    if (CountsAnalysis) {
        metadata_chat_states <- c(metadata_chat_states, "METADATA_ANALYSIS_MEAN_CONCENTRATION")
    }
    
    return(metadata_chat_states)
}


#' Multilevel meta-analysis by Food Subcategory
#' @param data Data frame with "SubCategory", "yi", "vi", "StudyID", "Prevalence", and "TotalUnitsTested"
#' @return List with: bar_plot, ridge_plot, funnel_plot, summary_table, publication_bias
multilevel_meta_analysis_by_food_subcategory <- function(data) {
  debug_file <- file.path("logs", "api.log")
  cat("=== MULTILEVEL META ANALYSIS BY FOOD SUBCATEGORY START ===\n", file = debug_file, append = TRUE)

  # Consider NA in FoodSubcategory as an additional level (instead of empty info)
  data$SubCategory = as.factor(ifelse(is.na(data$SubCategory), "NA", as.character(data$SubCategory)))
  dataSubCategory = subset(data, SubCategory != "")
  # Keep classes with more than 2 entries for meta-analysis
  dataSubCategory = sqldf("  SELECT d.*   FROM dataSubCategory AS d
    JOIN ( SELECT SubCategory FROM dataSubCategory GROUP BY SubCategory HAVING COUNT(*) > 1
    ) AS g ON d.SubCategory = g.SubCategory ")
  dataSubCategory = droplevels(dataSubCategory)

  # Bar Plot: Number of records per subcategory
  n_subcats <- length(unique(dataSubCategory$SubCategory))
  png_height <- max(400, 40 * n_subcats)
  tmp1 <- tempfile(fileext = ".png")
  png(tmp1, width = 800, height = png_height, res = 100)
  dataSubCategory %>%
    count(SubCategory) %>%
    ggplot(aes(x = reorder(SubCategory, -n), y = n, fill=reorder(SubCategory, -n))) +
    geom_bar(stat = "identity") +
    geom_text(aes(label = paste0(n)), vjust = 0.7) +
    xlab("Type")+ ylab("Number of records")+
    theme(legend.position="none") +
    coord_flip()
  print(last_plot())
  dev.off()
  bar_plot_bin <- readBin(tmp1, "raw", file.info(tmp1)$size)

  ## Density of prevalences
  n_subcats <- length(unique(dataSubCategory$SubCategory))
  png_height <- max(400, 50 * n_subcats)
  tmp2 <- tempfile(fileext = ".png")
  png(tmp2, width = 800, height = png_height, res = 100)
  p <- ggplot(dataSubCategory, aes(x = Prevalence, y = SubCategory, fill = SubCategory)) +
    stat_density_ridges(quantile_lines = TRUE,
                        quantiles = c(0.025, 0.5, 0.975),
                        alpha = 0.6, scale = 2.0) +
    theme_bw() +
    theme(legend.position = "none") +
    xlab("Prevalence")  +
    xlim(0, 1) +
    ylab("Type")
  print(p)
  dev.off()
  ridge_plot_bin <- readBin(tmp2, "raw", file.info(tmp2)$size)

  ## Multilevel meta-analysis with FoodSubCategory
  meta1SubCat <- rma.mv(yi, vi,
                        mod=~SubCategory-1 ,
                        random = list(~SubCategory|StudyID),
                        data=dataSubCategory, method="ML")
  
  resSubCat = data.frame(sort(unique(dataSubCategory$SubCategory)),
                        round( unname(PAStransf(meta1SubCat$b)), 3),
                        round(PAStransf(meta1SubCat$ci.lb), 3),
                        round(PAStransf(meta1SubCat$ci.ub), 3),
                        round(data.frame(meta1SubCat$pval), 4),
                        data.frame(table(dataSubCategory$SubCategory))$Freq,
                        seq(0,nrow(meta1SubCat$b)-1,by=1))
  names(resSubCat) <- c("Food subcategory", "Pooled prevalence", "95% CI lower", "95% CI upper", "p-value", "no. records", "pch marker")
  resSubCat[["pch marker"]] <- NULL

  ## Interpretation AI
  tau2 = meta1SubCat$tau2 #residual variability between studies
  sigma2 = var(residuals(meta1SubCat)) #variability within studies
  QEp = meta1SubCat$QEp # significance of the residual variability between studies; if lower than 0.05,there is still residual variability between studies
  QMp = meta1SubCat$QMp # significance of effect of moderators, if lower than 0.05, at least one class is different from the others
  R2 = 100*(cor(dataSubCategory$yi, predict(meta1SubCat)$pred))^2 # R2 is the % of variance explained by the Subcategory

  ai_interpretation <- list(
    tau2 = tau2,
    sigma2 = sigma2,
    QEp = QEp,
    QMp = QMp,
    R2 = R2
  )

  ## Funnel plot
  # Assume meta1SubCat is your model and dataSubCategory$SubCategory are the groups
  tmp3 <- tempfile(fileext = ".png")
  png(tmp3, width = 800, height = 600, res = 100)
  # Get unique subcategories and assign pch values
  unique_subcats <- sort(unique(dataSubCategory$SubCategory))
  pch_vals <- seq_along(unique_subcats) - 1
  pch_map <- setNames(pch_vals, unique_subcats)
  point_pch <- pch_map[as.character(dataSubCategory$SubCategory)]
  # Funnel plot with custom pch
  funnel(meta1SubCat, pch = point_pch)
  legend("topright",
        legend = unique_subcats,
        pch = pch_vals,
        title = "SubCategory",
        cex = 0.7)
  dev.off()
  funnel_plot_bin <- readBin(tmp3, "raw", file.info(tmp3)$size)

  ## Test of publication bias
  # Check enough data for publication bias (at least 2 non-NA yi/vi and column present)
  enough_pb_data <-
    all(c("yi", "vi", "SubCategory", "TotalUnitsTested", "StudyID") %in% names(dataSubCategory)) &&
    sum(!is.na(dataSubCategory$yi) & !is.na(dataSubCategory$vi)) >= 2 &&
    !all(is.na(dataSubCategory$TotalUnitsTested))

  publication_bias <- "Publication bias test not run (insufficient data)."
  if (enough_pb_data) {
    meta2SubCat <- tryCatch(
      rma.mv(yi, vi,
        mod = ~SubCategory + TotalUnitsTested,
        random = list(~SubCategory | StudyID),
        data = dataSubCategory, method = "ML"),
      error = function(e) NULL
    )
    if (!is.null(meta2SubCat) && !is.null(meta2SubCat$pval) && !is.null(meta2SubCat$b)) {
      pb_pval <- meta2SubCat$pval[nrow(meta2SubCat$b)]
      if (!is.na(pb_pval)) {
        if (pb_pval < 0.05) {
          publication_bias <- paste("The p-value of ", round(pb_pval, 5), " indicates that there is evidence of the presence of publication bias, and therefore the pooled prevalences may be distorted or inflated with the over-representation of studies with positive or statistically significant results.")
        } else {
          publication_bias <- paste("The p-value of ", round(pb_pval, 5), " indicates that there is no evidence of the presence of publication bias, and therefore the pooled prevalences are unlikely to be distorted or inflated with the over-representation of studies with positive or statistically significant results.")
        }
      }
    }
  }

  table_data <- list(
    metadata = list(
      table_title = "Summary table by food subcategory",
      columns = c("Food subcategory", "Pooled prevalence", "95% CI lower", "95% CI upper", "p-value", "no. records")
    ),
    table = resSubCat
  )

  cat("=== MULTILEVEL META ANALYSIS BY FOOD SUBCATEGORY END ===\n", file = debug_file, append = TRUE)
  list(
    bar_plot = bar_plot_bin,
    ridge_plot = ridge_plot_bin,
    table_data = table_data,
    funnel_plot = funnel_plot_bin,
    publication_bias = publication_bias,
    ai_interpretation = ai_interpretation,
    n_subcats = n_subcats
  )
}


#' Multilevel meta-analysis by FoodClass
#' @param data Data frame with "FoodClass", "yi", "vi", "StudyID", "Prevalence", and "TotalUnitsTested"
#' @return List with: bar_plot, ridge_plot, funnel_plot, summary_table, publication_bias
multilevel_meta_analysis_by_food_class <- function(data) {
  debug_file <- file.path("logs", "api.log")
  cat("=== MULTILEVEL META ANALYSIS BY FOOD CLASS START ===\n", file = debug_file, append = TRUE)

  # Consider NA in FoodClass as an additional level (instead of empty info)
  data$FoodClass = as.factor(ifelse(is.na(data$FoodClass), "NA", as.character(data$FoodClass)))
  dataFoodClass = subset (data, FoodClass != "")
  # Keep classes with more than 2 entries for meta-analysis
  dataFoodClass = sqldf("SELECT d.*   FROM dataFoodClass AS d
    JOIN ( SELECT FoodClass FROM dataFoodClass GROUP BY FoodClass HAVING COUNT(*) > 1
    ) AS g ON d.FoodClass = g.FoodClass ")
  dataFoodClass = droplevels(dataFoodClass)

  # Bar Plot: Number of records per foodclass ---
  n_subcats <- length(unique(dataFoodClass$FoodClass))
  png_height <- max(400, 40 * n_subcats)
  tmp1 <- tempfile(fileext = ".png")
  png(tmp1, width = 800, height = png_height, res = 100)
  dataFoodClass %>%
    count(FoodClass) %>%
    ggplot(aes(x = reorder(FoodClass, -n), y = n, fill=reorder(FoodClass, -n))) +
    geom_bar(stat = "identity") +
    geom_text(aes(label = paste0(n)), vjust = 0.7) +
    xlab("Type")+ ylab("Number of records")+
    theme(legend.position="none") +
    coord_flip()
  print(last_plot())
  dev.off()
  bar_plot_bin <- readBin(tmp1, "raw", file.info(tmp1)$size)

  ## Density of prevalences
  n_subcats <- length(unique(dataFoodClass$FoodClass))
  png_height <- max(400, 50 * n_subcats)
  tmp2 <- tempfile(fileext = ".png")
  png(tmp2, width = 800, height = png_height, res = 100)
  p <- ggplot(dataFoodClass, aes(x = Prevalence, y = FoodClass, fill = FoodClass)) +
    stat_density_ridges(quantile_lines = TRUE,
                        quantiles = c(0.025, 0.5, 0.975),
                        alpha = 0.6, scale=2.0) +
    theme_bw() +
    theme(legend.position = "none") +
    xlab("Prevalence")  +
    xlim(0,1) +
    ylab("Type")
  print(p)
  dev.off()
  ridge_plot_bin <- readBin(tmp2, "raw", file.info(tmp2)$size)

  ## Multilevel meta-analysis with FoodClass
  meta1FoodClass <- rma.mv(yi, vi,
                          mod=~FoodClass-1 ,
                          random = list(~FoodClass|StudyID),
                          data=dataFoodClass, method="ML")
  
  resFoodClass = data.frame(sort(unique(dataFoodClass$FoodClass)),
                            round( unname(PAStransf(meta1FoodClass$b)), 3),
                            round(PAStransf(meta1FoodClass$ci.lb), 3),
                            round(PAStransf(meta1FoodClass$ci.ub), 3),
                            round(data.frame(meta1FoodClass$pval), 4),
                            data.frame(table(dataFoodClass$FoodClass))$Freq,
                            seq(0,nrow(meta1FoodClass$b)-1,by=1))
  names(resFoodClass) <- c("Food class", "Pooled prevalence", "95% CI lower", "95% CI upper", "p-value", "no. records", "pch marker")
  resFoodClass[["pch marker"]] <- NULL

  ## Interpretation AI
  tau2 = meta1FoodClass$tau2 #variability between studies
  sigma2 = var(residuals(meta1FoodClass)) #variability within studies
  QEp = meta1FoodClass$QEp # significance of the residual variability between studies
  QMp = meta1FoodClass$QMp # significance of effect of moderators
  R2 = 100*(cor(dataFoodClass$yi, predict(meta1FoodClass)$pred))^2 # R2 is the % of variance explained by the FoodClass
  
  ai_interpretation <- list(
    tau2 = tau2,
    sigma2 = sigma2,
    QEp = QEp,
    QMp = QMp,
    R2 = R2
  )

  ## Funnel plot
  ## Assume meta1FoodClass is your model and dataFoodClass$FoodClass are the groups
  tmp3 <- tempfile(fileext = ".png")
  png(tmp3, width = 800, height = 600, res = 100)
  ## Get unique foodclass and assign pch values
  unique_foodclasses <- sort(unique(dataFoodClass$FoodClass))
  pch_vals <- seq_along(unique_foodclasses) - 1
  pch_map <- setNames(pch_vals, unique_foodclasses)
  point_pch <- pch_map[as.character(dataFoodClass$FoodClass)]
  ## Funnel plot with custom pch
  funnel(meta1FoodClass, pch = point_pch)
  legend("topright",
        legend = unique_foodclasses,
        pch = pch_vals,
        title = "FoodClass",
        cex = 0.7)
  dev.off()
  funnel_plot_bin <- readBin(tmp3, "raw", file.info(tmp3)$size)

  ## Test of publication bias
  ## Check enough data for publication bias (at least 2 non-NA yi/vi and column present)
  enough_pb_data <-
    all(c("yi", "vi", "FoodClass", "TotalUnitsTested", "StudyID") %in% names(dataFoodClass)) &&
    sum(!is.na(dataFoodClass$yi) & !is.na(dataFoodClass$vi)) >= 2 &&
    !all(is.na(dataFoodClass$TotalUnitsTested))

  publication_bias <- "Publication bias test not run (insufficient data)."
  if (enough_pb_data) {
    meta2FoodClass <- tryCatch(
      rma.mv(yi, vi,
        mod = ~FoodClass + TotalUnitsTested,
        random = list(~FoodClass | StudyID),
        data = dataFoodClass, method = "ML"),
      error = function(e) NULL
    )
    if (!is.null(meta2FoodClass) && !is.null(meta2FoodClass$pval) && !is.null(meta2FoodClass$b)) {
      pb_pval <- meta2FoodClass$pval[nrow(meta2FoodClass$b)]
      if (!is.na(pb_pval)) {
        if (pb_pval < 0.05) {
          publication_bias <- paste("The p-value of ", round(pb_pval, 5), " indicates that there is evidence of the presence of publication bias, and therefore the pooled prevalences may be distorted or inflated with the over-representation of studies with positive or statistically significant results.")
        } else {
          publication_bias <- paste("The p-value of ", round(pb_pval, 5), " indicates that there is no evidence of the presence of publication bias, and therefore the pooled prevalences are unlikely to be distorted or inflated with the over-representation of studies with positive or statistically significant results.")
        }
      }
    }
  }

  table_data <- list(
    metadata = list(
      table_title = "Summary table by food class",
      columns = c("Food class", "Pooled prevalence", "95% CI lower", "95% CI upper", "p-value", "no. records")
    ),
    table = resFoodClass
  )

  cat("=== MULTILEVEL META ANALYSIS BY FOOD CLASS END ===\n", file = debug_file, append = TRUE)
  list(
    bar_plot = bar_plot_bin,
    ridge_plot = ridge_plot_bin,
    table_data = table_data,
    funnel_plot = funnel_plot_bin,
    publication_bias = publication_bias,
    ai_interpretation = ai_interpretation,
    n_subcats = n_subcats
  )
}


#' Multilevel meta-analysis by FoodSubClass
#' @param data Data frame with "FoodSubClass", "yi", "vi", "StudyID", "Prevalence", and "TotalUnitsTested"
#' @return List with: bar_plot, ridge_plot, funnel_plot, summary_table, publication_bias
multilevel_meta_analysis_by_food_subclass <- function(data) {
  debug_file <- file.path("logs", "api.log")
  cat("=== MULTILEVEL META ANALYSIS BY FOOD SUBCLASS START ===\n", file = debug_file, append = TRUE)

  # Consider NA in FoodSubClass as an additional level (instead of empty info)
  data$FoodSubClass = as.factor(ifelse(is.na(data$FoodSubClass), "NA", as.character(data$FoodSubClass)))
  dataFoodSubClass = subset (data, FoodSubClass != "")
  # Keep classes with more than 2 entries for meta-analysis
  dataFoodSubClass = sqldf("  SELECT d.*   FROM dataFoodSubClass AS d
    JOIN ( SELECT FoodSubClass FROM dataFoodSubClass GROUP BY FoodSubClass HAVING COUNT(*) > 1
    ) AS g ON d.FoodSubClass = g.FoodSubClass ")
  dataFoodSubClass = droplevels(dataFoodSubClass)

  # Bar Plot: Number of records per foodsubclass ---
  n_subcats <- length(unique(dataFoodSubClass$FoodSubClass))
  png_height <- max(400, 40 * n_subcats)
  tmp1 <- tempfile(fileext = ".png")
  png(tmp1, width = 800, height = png_height, res = 100)
  dataFoodSubClass %>%
    count(FoodSubClass) %>%
    ggplot(aes(x = reorder(FoodSubClass, -n), y = n, fill=reorder(FoodSubClass, -n))) +
    geom_bar(stat = "identity") +
    geom_text(aes(label = paste0(n)), vjust = 0.7) +
    xlab("Type")+ ylab("Number of records")+
    theme(legend.position="none") +
    coord_flip()
  print(last_plot())
  dev.off()
  bar_plot_bin <- readBin(tmp1, "raw", file.info(tmp1)$size)

  ## Density of prevalences
  n_subcats <- length(unique(dataFoodSubClass$FoodSubClass))
  png_height <- max(400, 50 * n_subcats)
  tmp2 <- tempfile(fileext = ".png")
  png(tmp2, width = 800, height = png_height, res = 100)
  p <- ggplot(dataFoodSubClass, aes(x = Prevalence, y = FoodSubClass, fill = FoodSubClass)) +
    stat_density_ridges(quantile_lines = TRUE,
                        quantiles = c(0.025, 0.5, 0.975),
                        alpha = 0.6, scale=2.0) +
    theme_bw() +
    theme(legend.position = "none") +
    xlab("Prevalence")  +
    xlim(0,1) +
    ylab("Type")
  print(p)
  dev.off()
  ridge_plot_bin <- readBin(tmp2, "raw", file.info(tmp2)$size)

  ## Multilevel meta-analysis with FoodSubClass
  meta1FoodSubClass <- rma.mv(yi, vi,
                          mod=~FoodSubClass-1 ,
                          random = list(~FoodSubClass|StudyID),
                          data=dataFoodSubClass, method="ML")
  
  resFoodSubClass = data.frame(sort(unique(dataFoodSubClass$FoodSubClass)),
                          round ( unname(PAStransf(meta1FoodSubClass$b)), 3),
                          round (PAStransf(meta1FoodSubClass$ci.lb), 3),
                          round (PAStransf(meta1FoodSubClass$ci.ub), 3),
                          round(data.frame(meta1FoodSubClass$pval), 4),
                          data.frame(table(dataFoodSubClass$FoodSubClass))$Freq,
                          seq(0,nrow(meta1FoodSubClass$b)-1,by=1))
  names(resFoodSubClass) <- c("Food subclass", "Pooled prevalence", "95% CI lower", "95% CI upper", "p-value", "no. records", "pch marker")
  resFoodSubClass[["pch marker"]] <- NULL

  ## Interpretation AI
  tau2 = meta1FoodSubClass$tau2 #variability between studies
  sigma2 = var(residuals(meta1FoodSubClass)) #variability within studies
  QEp = meta1FoodSubClass$QEp # significance of the residual variability between studies
  QMp = meta1FoodSubClass$QMp # significance of effect of moderators
  R2 = 100*(cor(dataFoodSubClass$yi, predict(meta1FoodSubClass)$pred))^2 # R2 is the % of variance explained by the FoodSubClass

  ai_interpretation <- list(
    tau2 = tau2,
    sigma2 = sigma2,
    QEp = QEp,
    QMp = QMp,
    R2 = R2
  )

  ## Funnel plot
  ## Assume meta1FoodSubClass is your model and dataFoodSubClass$FoodSubClass are the groups
  tmp3 <- tempfile(fileext = ".png")
  png(tmp3, width = 800, height = 600, res = 100)
  ## Get unique foodSubclass and assign pch values
  unique_foodsubclasses <- sort(unique(dataFoodSubClass$FoodSubClass))
  pch_vals <- seq_along(unique_foodsubclasses) - 1
  pch_map <- setNames(pch_vals, unique_foodsubclasses)
  point_pch <- pch_map[as.character(dataFoodSubClass$FoodSubClass)]
  ## Funnel plot with custom pch
  funnel(meta1FoodSubClass, pch = point_pch)
  legend("topright",
        legend = unique_foodsubclasses,
        pch = pch_vals,
        title = "FoodSubClass",
        cex = 0.7)
  dev.off()
  funnel_plot_bin <- readBin(tmp3, "raw", file.info(tmp3)$size)

  ## Test of publication bias
  ## Check enough data for publication bias (at least 2 non-NA yi/vi and column present)
  enough_pb_data <-
    all(c("yi", "vi", "FoodSubClass", "TotalUnitsTested", "StudyID") %in% names(dataFoodSubClass)) &&
    sum(!is.na(dataFoodSubClass$yi) & !is.na(dataFoodSubClass$vi)) >= 2 &&
    !all(is.na(dataFoodSubClass$TotalUnitsTested))

  publication_bias <- "Publication bias test not run (insufficient data)."
  if (enough_pb_data) {
    meta2FoodSubClass <- tryCatch(
      rma.mv(yi, vi,
        mod = ~FoodSubClass + TotalUnitsTested,
        random = list(~FoodSubClass | StudyID),
        data = dataFoodSubClass, method = "ML"),
      error = function(e) NULL
    )
    if (!is.null(meta2FoodSubClass) && !is.null(meta2FoodSubClass$pval) && !is.null(meta2FoodSubClass$b)) {
      pb_pval <- meta2FoodSubClass$pval[nrow(meta2FoodSubClass$b)]
      if (!is.na(pb_pval)) {
        if (pb_pval < 0.05) {
          publication_bias <- paste("The p-value of ", round(pb_pval, 5), " indicates that there is evidence of the presence of publication bias, and therefore the pooled prevalences may be distorted or inflated with the over-representation of studies with positive or statistically significant results.")
        } else {
          publication_bias <- paste("The p-value of ", round(pb_pval, 5), " indicates that there is no evidence of the presence of publication bias, and therefore the pooled prevalences are unlikely to be distorted or inflated with the over-representation of studies with positive or statistically significant results.")
        }
      }
    }
  }

  table_data <- list(
    metadata = list(
      table_title = "Summary table by food subclass",
      columns = c("Food subclass", "Pooled prevalence", "95% CI lower", "95% CI upper", "p-value", "no. records")
    ),
    table = resFoodSubClass
  )
  
  cat("=== MULTILEVEL META ANALYSIS BY FOOD SUBCLASS END ===\n", file = debug_file, append = TRUE)
  list(
    bar_plot = bar_plot_bin,
    ridge_plot = ridge_plot_bin,
    table_data = table_data,
    funnel_plot = funnel_plot_bin,
    publication_bias = publication_bias,
    ai_interpretation = ai_interpretation,
    n_subcats = n_subcats
  )
}


#' Multilevel meta-analysis by FoodClassSpecie
#' @param data Data frame with "FoodClassSpecie", "yi", "vi", "StudyID", "Prevalence", and "TotalUnitsTested"
#' @return List with: bar_plot, ridge_plot, funnel_plot, summary_table, publication_bias
multilevel_meta_analysis_by_food_class_specie <- function(data) {
  debug_file <- file.path("logs", "api.log")
  cat("=== MULTILEVEL META ANALYSIS BY FOOD CLASS SPECIE START ===\n", file = debug_file, append = TRUE)

  # Consider NA in FoodClassSpecie as an additional level and delete empty spaces (from old insertions)
  data$FoodClassSpecie = as.factor(ifelse(is.na(data$FoodClassSpecie), "NA", as.character(data$FoodClassSpecie)))
  dataFoodClassSpecie = subset (data, FoodClassSpecie != "")
  # Keep classes with more than 2 entries for meta-analysis
  dataFoodClassSpecie = sqldf("  SELECT d.*   FROM dataFoodClassSpecie AS d
    JOIN ( SELECT FoodClassSpecie FROM dataFoodClassSpecie GROUP BY FoodClassSpecie HAVING COUNT(*) > 1
    ) AS g ON d.FoodClassSpecie = g.FoodClassSpecie ")
  dataFoodClassSpecie = droplevels(dataFoodClassSpecie)

  # Bar Plot: Number of records per foodclassspecie ---
  n_subcats <- length(unique(dataFoodClassSpecie$FoodClassSpecie))
  png_height <- max(400, 40 * n_subcats)
  tmp1 <- tempfile(fileext = ".png")
  png(tmp1, width = 800, height = png_height, res = 100)
  dataFoodClassSpecie %>%
    count(FoodClassSpecie) %>%
    ggplot(aes(x = reorder(FoodClassSpecie, -n), y = n, fill=reorder(FoodClassSpecie, -n))) +
    geom_bar(stat = "identity") +
    geom_text(aes(label = paste0(n)), vjust = 0.7) +
    xlab("Type")+ ylab("Number of records")+
    theme(legend.position="none") +
    coord_flip()
  print(last_plot())
  dev.off()
  bar_plot_bin <- readBin(tmp1, "raw", file.info(tmp1)$size)

  ## Density of prevalences
  n_subcats <- length(unique(dataFoodClassSpecie$FoodClassSpecie))
  png_height <- max(400, 50 * n_subcats)
  tmp2 <- tempfile(fileext = ".png")
  png(tmp2, width = 800, height = png_height, res = 100)
  p <- ggplot(dataFoodClassSpecie, aes(x = Prevalence, y = FoodClassSpecie, fill = FoodClassSpecie)) +
    stat_density_ridges(quantile_lines = TRUE,
                        quantiles = c(0.025, 0.5, 0.975),
                        alpha = 0.6, scale=2.0) +
    theme_bw() +
    theme(legend.position = "none") +
    xlab("Prevalence")  +
    xlim(0,1) +
    ylab("Type")
  print(p)
  dev.off()
  ridge_plot_bin <- readBin(tmp2, "raw", file.info(tmp2)$size)

  ## Multilevel meta-analysis with FoodClassSpecie
  meta1FoodClassSpecie <- rma.mv(yi, vi,
                        mod=~FoodClassSpecie-1 ,
                        random = list(~FoodClassSpecie|StudyID),
                        data=dataFoodClassSpecie, method="ML")
  
  resFoodClassSpecie = data.frame(sort(unique(dataFoodClassSpecie$FoodClassSpecie)),
                        round ( unname(PAStransf(meta1FoodClassSpecie$b)), 3),
                        round (PAStransf(meta1FoodClassSpecie$ci.lb), 3),
                        round (PAStransf(meta1FoodClassSpecie$ci.ub), 3),
                        round(data.frame(meta1FoodClassSpecie$pval), 4),
                        data.frame(table(dataFoodClassSpecie$FoodClassSpecie))$Freq,
                        seq(0,nrow(meta1FoodClassSpecie$b)-1,by=1))
  names(resFoodClassSpecie) <- c("Food class specie", "Pooled prevalence", "95% CI lower", "95% CI upper", "p-value", "no. records", "pch marker")
  resFoodClassSpecie[["pch marker"]] <- NULL

  ## Interpretation AI
  tau2 = meta1FoodClassSpecie$tau2 #variability between studies
  sigma2 = var(residuals(meta1FoodClassSpecie)) #variability within studies
  QEp = meta1FoodClassSpecie$QEp # significance of the residual variability between studies
  QMp = meta1FoodClassSpecie$QMp # significance of effect of moderators
  R2 = 100*(cor(dataFoodClassSpecie$yi, predict(meta1FoodClassSpecie)$pred))^2 # R2 is the % of variance explained by the FoodClassSpecie

  ai_interpretation <- list(
    tau2 = tau2,
    sigma2 = sigma2,
    QEp = QEp,
    QMp = QMp,
    R2 = R2
  )

  ## Funnel plot
  ## Assume meta1FoodClassSpecie is your model and dataFoodClassSpecie$FoodClassSpecie are the groups
  tmp3 <- tempfile(fileext = ".png")
  png(tmp3, width = 800, height = 600, res = 100)
  ## Get unique foodClassSpecie and assign pch values
  unique_foodclassspecies <- sort(unique(dataFoodClassSpecie$FoodClassSpecie))
  pch_vals <- seq_along(unique_foodclassspecies) - 1
  pch_map <- setNames(pch_vals, unique_foodclassspecies)
  point_pch <- pch_map[as.character(dataFoodClassSpecie$FoodClassSpecie)]
  ## Funnel plot with custom pch
  funnel(meta1FoodClassSpecie, pch = point_pch)
  legend("topright",
        legend = unique_foodclassspecies,
        pch = pch_vals,
        title = "FoodClassSpecie",
        cex = 0.7)
  dev.off()
  funnel_plot_bin <- readBin(tmp3, "raw", file.info(tmp3)$size)

  ## Test of publication bias
  ## Check enough data for publication bias (at least 2 non-NA yi/vi and column present)
  enough_pb_data <-
    all(c("yi", "vi", "FoodClassSpecie", "TotalUnitsTested", "StudyID") %in% names(dataFoodClassSpecie)) &&
    sum(!is.na(dataFoodClassSpecie$yi) & !is.na(dataFoodClassSpecie$vi)) >= 2 &&
    !all(is.na(dataFoodClassSpecie$TotalUnitsTested))

  publication_bias <- "Publication bias test not run (insufficient data)."
  if (enough_pb_data) {
    meta2FoodClassSpecie <- tryCatch(
      rma.mv(yi, vi,
        mod = ~FoodClassSpecie + TotalUnitsTested,
        random = list(~FoodClassSpecie | StudyID),
        data = dataFoodClassSpecie, method = "ML"),
      error = function(e) NULL
    )
    if (!is.null(meta2FoodClassSpecie) && !is.null(meta2FoodClassSpecie$pval) && !is.null(meta2FoodClassSpecie$b)) {
      pb_pval <- meta2FoodClassSpecie$pval[nrow(meta2FoodClassSpecie$b)]
      if (!is.na(pb_pval)) {
        if (pb_pval < 0.05) {
          publication_bias <- paste("The p-value of ", round(pb_pval, 5), " indicates that there is evidence of the presence of publication bias, and therefore the pooled prevalences may be distorted or inflated with the over-representation of studies with positive or statistically significant results.")
        } else {
          publication_bias <- paste("The p-value of ", round(pb_pval, 5), " indicates that there is no evidence of the presence of publication bias, and therefore the pooled prevalences are unlikely to be distorted or inflated with the over-representation of studies with positive or statistically significant results.")
        }
      }
    }
  }

  table_data <- list(
    metadata = list(
      table_title = "Summary table by food class specie",
      columns = c("Food class specie", "Pooled prevalence", "95% CI lower", "95% CI upper", "p-value", "no. records")
    ),
    table = resFoodClassSpecie
  )

  cat("=== MULTILEVEL META ANALYSIS BY FOOD CLASS SPECIE END ===\n", file = debug_file, append = TRUE)
    list(
      bar_plot = bar_plot_bin,
      ridge_plot = ridge_plot_bin,
      table_data = table_data,
      funnel_plot = funnel_plot_bin,
      publication_bias = publication_bias,
      ai_interpretation = ai_interpretation,
      n_subcats = n_subcats
    )
}


#' Multilevel meta-analysis by OrganSampled
#' @param data Data frame with "OrganSampled", "yi", "vi", "StudyID", "Prevalence", and "TotalUnitsTested"
#' @return List with: bar_plot, ridge_plot, funnel_plot, summary_table, publication_bias
multilevel_meta_analysis_by_organ_sampled <- function(data) {
  debug_file <- file.path("logs", "api.log")
  cat("=== MULTILEVEL META ANALYSIS BY ORGAN SAMPLED START ===\n", file = debug_file, append = TRUE)

  # Consider NA in Organ sampled as an additional level , following line not needed
  # In OrganSampled, empty spaces must be deleted
  dataSource = subset (data, OrganSampled != "")
  # Keep classes with more than 2 entries for meta-analysis
  dataSource = sqldf("  SELECT d.*   FROM dataSource AS d
    JOIN ( SELECT OrganSampled FROM dataSource GROUP BY OrganSampled HAVING COUNT(*) > 1
    ) AS g ON d.OrganSampled = g.OrganSampled ")
  dataSource = droplevels(dataSource)

  # Bar Plot: Number of records per organ sampled ---
  n_subcats <- length(unique(dataSource$OrganSampled))
  png_height <- max(400, 40 * n_subcats)
  tmp1 <- tempfile(fileext = ".png")
  png(tmp1, width = 800, height = png_height, res = 100)
  dataSource %>%
    count(OrganSampled) %>%
    ggplot(aes(x = reorder(OrganSampled, -n), y = n, fill=reorder(OrganSampled, -n))) +
    geom_bar(stat = "identity") +
    geom_text(aes(label = paste0(n)), vjust = 0.7) +
    xlab("Type")+ ylab("Number of records")+
    theme(legend.position="none") +
    coord_flip()
  print(last_plot())
  dev.off()
  bar_plot_bin <- readBin(tmp1, "raw", file.info(tmp1)$size)

  ## Density of prevalences
  n_subcats <- length(unique(dataSource$OrganSampled))
  png_height <- max(400, 50 * n_subcats)
  tmp2 <- tempfile(fileext = ".png")
  png(tmp2, width = 800, height = png_height, res = 100)
  p <- ggplot(dataSource, aes(x = Prevalence, y = OrganSampled, fill = OrganSampled)) +
    stat_density_ridges(quantile_lines = TRUE,
                        quantiles = c(0.025, 0.5, 0.975),
                        alpha = 0.6, scale=2.0) +
    theme_bw() +
    theme(legend.position = "none") +
    xlab("Prevalence")  +
    xlim(0,1) +
    ylab("Type")
  print(p)
  dev.off()
  ridge_plot_bin <- readBin(tmp2, "raw", file.info(tmp2)$size)

  ## Multilevel meta-analysis with OrganSampled
  meta1Organ <- rma.mv(yi, vi,
                      mod=~OrganSampled-1 ,
                      random = list(~OrganSampled|StudyID),
                      #slab   = paste(Label, " -", CountrySampling),
                      #struct="UN",
                      data=dataSource, method="ML")
  
  resOrgan = data.frame(sort(unique(dataSource$OrganSampled)),
                        round ( unname(PAStransf(meta1Organ$b)), 3),
                        round (PAStransf(meta1Organ$ci.lb), 3),
                        round (PAStransf(meta1Organ$ci.ub), 3),
                        round(meta1Organ$pval, 4),
                        data.frame(table(dataSource$OrganSampled))$Freq,
                        seq(0,nrow(meta1Organ$b)-1,by=1))
  names(resOrgan) <- c("Organ sampled", "Pooled prevalence", "95% CI lower", "95% CI upper", "p-value", "no. records", "pch marker")
  resOrgan[["pch marker"]] <- NULL

  ## Interpretation AI
  tau2 = meta1Organ$tau2 #variability between studies
  sigma2 = var(residuals(meta1Organ)) #variability within studies
  QEp = meta1Organ$QEp # significance of the residual variability between studies
  QMp = meta1Organ$QMp # significance of effect of moderators
  R2 = 100*(cor(dataSource$yi, predict(meta1Organ)$pred))^2 # R2 is the % of variance explained by the OrganSampled

  ai_interpretation <- list(
    tau2 = tau2,
    sigma2 = sigma2,
    QEp = QEp,
    QMp = QMp,
    R2 = R2
  )

  ## Funnel plot
  ## Assume meta1Organ is your model and dataSource$OrganSampled are the groups
  tmp3 <- tempfile(fileext = ".png")
  png(tmp3, width = 800, height = 600, res = 100)
  ## Get unique OrganSampled and assign pch values
  unique_organSampled <- sort(unique(dataSource$OrganSampled))
  pch_vals <- seq_along(unique_organSampled) - 1
  pch_map <- setNames(pch_vals, unique_organSampled)
  point_pch <- pch_map[as.character(dataSource$OrganSampled)]
  ## Funnel plot with custom pch
  funnel(meta1Organ, pch = point_pch)
  legend("topright",
        legend = unique_organSampled,
        pch = pch_vals,
        title = "OrganSampled",
        cex = 0.7)
  dev.off()
  funnel_plot_bin <- readBin(tmp3, "raw", file.info(tmp3)$size)

  ## Test of publication bias
  ## Check enough data for publication bias (at least 2 non-NA yi/vi and column present)
  enough_pb_data <-
    all(c("yi", "vi", "OrganSampled", "TotalUnitsTested", "StudyID") %in% names(dataSource)) &&
    sum(!is.na(dataSource$yi) & !is.na(dataSource$vi)) >= 2 &&
    !all(is.na(dataSource$TotalUnitsTested))

  publication_bias <- "Publication bias test not run (insufficient data)."
  if (enough_pb_data) {
    meta2Organ <- tryCatch(
      rma.mv(yi, vi,
        mod = ~OrganSampled + TotalUnitsTested,
        random = list(~OrganSampled | StudyID),
        data = dataSource, method = "ML"),
      error = function(e) NULL
    )
    if (!is.null(meta2Organ) && !is.null(meta2Organ$pval) && !is.null(meta2Organ$b)) {
      pb_pval <- meta2Organ$pval[nrow(meta2Organ$b)]
      if (!is.na(pb_pval)) {
        if (pb_pval < 0.05) {
          publication_bias <- paste("The p-value of ", round(pb_pval, 5), " indicates that there is evidence of the presence of publication bias, and therefore the pooled prevalences may be distorted or inflated with the over-representation of studies with positive or statistically significant results.")
        } else {
          publication_bias <- paste("The p-value of ", round(pb_pval, 5), " indicates that there is no evidence of the presence of publication bias, and therefore the pooled prevalences are unlikely to be distorted or inflated with the over-representation of studies with positive or statistically significant results.")
        }
      }
    }
  }

  table_data <- list(
    metadata = list(
      table_title = "Summary table by organ sampled",
      columns = c("Organ sampled", "Pooled prevalence", "95% CI lower", "95% CI upper", "p-value", "no. records")
    ),
    table = resOrgan
  )

  cat("=== MULTILEVEL META ANALYSIS BY ORGAN SAMPLED END ===\n", file = debug_file, append = TRUE)
      list(
        bar_plot = bar_plot_bin,
        ridge_plot = ridge_plot_bin,
        table_data = table_data,
        funnel_plot = funnel_plot_bin,
        publication_bias = publication_bias,
        ai_interpretation = ai_interpretation,
        n_subcats = n_subcats
      )
}

#' Multilevel meta-analysis by EssayDet
#' @param data Data frame with "EssayDet", "yi", "vi", "StudyID", "Prevalence", and "TotalUnitsTested"
#' @return List with: bar_plot, ridge_plot, funnel_plot, summary_table, publication_bias
multilevel_meta_analysis_by_essay_detection <- function(data) {
  debug_file <- file.path("logs", "api.log")
  cat("=== MULTILEVEL META ANALYSIS BY ESSAY DET START ===\n", file = debug_file, append = TRUE)

  dataSource = subset(data, Prevalence_EssayDet != "")
  dataSource = sqldf("  SELECT d.*   FROM dataSource AS d
    JOIN ( SELECT Prevalence_EssayDet FROM dataSource GROUP BY Prevalence_EssayDet HAVING COUNT(*) > 1
    ) AS g ON d.Prevalence_EssayDet = g.Prevalence_EssayDet ")
  dataSource = droplevels(dataSource)

  # Bar Plot: Number of records per EssayDet ---
  n_subcats <- length(unique(dataSource$Prevalence_EssayDet))
  png_height <- max(400, 40 * n_subcats)
  tmp1 <- tempfile(fileext = ".png")
  png(tmp1, width = 800, height = png_height, res = 100)
  dataSource %>%
    count(Prevalence_EssayDet) %>%
    ggplot(aes(x = reorder(Prevalence_EssayDet, -n), y = n, fill=reorder(Prevalence_EssayDet, -n))) +
    geom_bar(stat = "identity") +
    geom_text(aes(label = paste0(n)), vjust = 0.7) +
    xlab("Type")+ ylab("Number of records")+
    theme(legend.position="none") +
    coord_flip()
  print(last_plot())
  dev.off()
  bar_plot_bin <- readBin(tmp1, "raw", file.info(tmp1)$size)

  ## Density of prevalences
  n_subcats <- length(unique(dataSource$Prevalence_EssayDet))
  png_height <- max(400, 50 * n_subcats)
  tmp2 <- tempfile(fileext = ".png")
  png(tmp2, width = 800, height = png_height, res = 100)
  p <- ggplot(dataSource, aes(x = Prevalence, y = Prevalence_EssayDet, fill = Prevalence_EssayDet)) +
    stat_density_ridges(quantile_lines = TRUE,
                        quantiles = c(0.025, 0.5, 0.975),
                        alpha = 0.6, scale=2.0) +
    theme_bw() +
    theme(legend.position = "none") +
    xlab("Prevalence")  +
    xlim(0,1) +
    ylab("Type")
  print(p)
  dev.off()
  ridge_plot_bin <- readBin(tmp2, "raw", file.info(tmp2)$size)

  ## Multilevel meta-analysis with Prevalence_EssayDet
  meta1Essay <- rma.mv(yi, vi,
                      mod=~Prevalence_EssayDet-1 ,
                      random = list(~1|StudyID),
                      data=dataSource, method="ML")
  
  resEssay = data.frame(sort(unique(dataSource$Prevalence_EssayDet)),
                        round ( unname(PAStransf(meta1Essay$b)), 3),
                        round (PAStransf(meta1Essay$ci.lb), 3),
                        round (PAStransf(meta1Essay$ci.ub), 3),
                        round(data.frame(meta1Essay$pval), 4),
                        data.frame(table(dataSource$Prevalence_EssayDet))$Freq,
                        seq(0,nrow(meta1Essay$b)-1,by=1))
  names(resEssay) <- c("Essay detection", "Pooled prevalence", "95% CI lower", "95% CI upper", "p-value", "no. records", "pch marker")
  resEssay[["pch marker"]] <- NULL

  ## Interpretation AI
  tau2 = meta1Essay$tau2 #residual variability between studies
  sigma2 = var(residuals(meta1Essay)) #variability within studies
  QEp = meta1Essay$QEp # significance of the residual variability between studies
  QMp = meta1Essay$QMp # significance of effect of moderators
  R2 = 100*(cor(dataSource$yi, predict(meta1Essay)$pred))^2 # R2 is the % of variance explained by the Prevalence_EssayDet

  ai_interpretation <- list(
    tau2 = tau2,
    sigma2 = sigma2,
    QEp = QEp,
    QMp = QMp,
    R2 = R2
  )

  ## Funnel plot
  ## Assume meta1Essay is your model and dataSource$Prevalence_EssayDet are the groups
  tmp3 <- tempfile(fileext = ".png")
  png(tmp3, width = 800, height = 600, res = 100)
  ## Get unique Prevalence_EssayDet and assign pch values
  unique_essay_dets <- sort(unique(dataSource$Prevalence_EssayDet))
  pch_vals <- seq_along(unique_essay_dets) - 1
  pch_map <- setNames(pch_vals, unique_essay_dets)
  point_pch <- pch_map[as.character(dataSource$Prevalence_EssayDet)]
  ## Funnel plot with custom pch
  funnel(meta1Essay, pch = point_pch)
  legend("topright",
        legend = unique_essay_dets,
        pch = pch_vals,
        title = "EssayDet",
        cex = 0.7)
  dev.off()
  funnel_plot_bin <- readBin(tmp3, "raw", file.info(tmp3)$size)

  ## Test of publication bias
  ## Check enough data for publication bias (at least 2 non-NA yi/vi and column present)
  enough_pb_data <-
    all(c("yi", "vi", "Prevalence_EssayDet", "TotalUnitsTested", "StudyID") %in% names(dataSource)) &&
    sum(!is.na(dataSource$yi) & !is.na(dataSource$vi)) >= 2 &&
    !all(is.na(dataSource$TotalUnitsTested))

  publication_bias <- "Publication bias test not run (insufficient data)."
  if (enough_pb_data) {
    meta2Essay <- tryCatch(
      rma.mv(yi, vi,
        mod = ~Prevalence_EssayDet + TotalUnitsTested,
        random = list(~1 | StudyID),
        data = dataSource, method = "ML"),
      error = function(e) NULL
    )
    if (!is.null(meta2Essay) && !is.null(meta2Essay$pval) && !is.null(meta2Essay$b)) {
      pb_pval <- meta2Essay$pval[nrow(meta2Essay$b)]
      if (!is.na(pb_pval)) {
        if (pb_pval < 0.05) {
          publication_bias <- paste("The p-value of ", round(pb_pval, 5), " indicates that there is evidence of the presence of publication bias, and therefore the pooled prevalences may be distorted or inflated with the over-representation of studies with positive or statistically significant results.")
        } else {
          publication_bias <- paste("The p-value of ", round(pb_pval, 5), " indicates that there is no evidence of the presence of publication bias, and therefore the pooled prevalences are unlikely to be distorted or inflated with the over-representation of studies with positive or statistically significant results.")
        }
      }
    }
  }

  table_data <- list(
    metadata = list(
      table_title = "Summary table by essay detection",
      columns = c("Essay detection", "Pooled prevalence", "95% CI lower", "95% CI upper", "p-value", "no. records")
    ),
    table = resEssay
  )

  cat("=== MULTILEVEL META ANALYSIS BY ESSAY DET END ===\n", file = debug_file, append = TRUE)
  list(
    bar_plot = bar_plot_bin,
    ridge_plot = ridge_plot_bin,
    table_data = table_data,
    funnel_plot = funnel_plot_bin,
    publication_bias = publication_bias,
    ai_interpretation = ai_interpretation,
    n_subcats = n_subcats
  )
}


#' Multilevel meta-analysis by MeanConcentration
#' @param data Data frame with "Count_MeanConcentration", "SubCategory", "SampleWUnit", "Count_CountsUnit", "TotalUnitsTested", "AreResultsExtrapolated"
#' @return List with: summary table, individual counts summary, and debug information
multilevel_meta_analysis_by_mean_concentration <- function(data) {
  debug_file <- file.path("logs", "api.log")
  cat("=== MULTILEVEL META ANALYSIS BY MEAN CONCENTRATION START ===\n", file = debug_file, append = TRUE)

  # Start the initial processing pipeline
  dataCounts <- data %>%
    filter(!is.na(Count_MeanConcentration) & Count_MeanConcentration != "") %>%
    mutate(
      MeanConcentration = as.numeric(Count_MeanConcentration),
      MeanConcentration = ifelse(Count_CountsUnit == 'Raw', log10(MeanConcentration), MeanConcentration),
      MeanConcentration = ifelse(SampleWUnit == 'L', MeanConcentration - log10(1000), MeanConcentration)
    )
  
  if ("AreResultsExtrapolated" %in% names(dataCounts)) {
    # If the column exists, apply all case_when conditions
    dataCounts <- dataCounts %>%
      mutate(
        SampleWUnit = case_when(
          AreResultsExtrapolated == '#/g DG' ~ 'g digestive tissue',
          AreResultsExtrapolated == '#/g WF' ~ 'g whole flesh',
          SampleWUnit == 'L' ~ 'ml',
          TRUE ~ as.character(SampleWUnit)
        )
      )
  } else {
    # If the column is MISSING, apply a simplified version
    dataCounts <- dataCounts %>%
      mutate(
        SampleWUnit = case_when(
          SampleWUnit == 'L' ~ 'ml',
          TRUE ~ as.character(SampleWUnit)
        )
      )
  }
  
  dataCounts <- dataCounts %>% droplevels()

  # Post-Filtering Data Check
  if (nrow(dataCounts) < 2) {
    return(list(error = "Not enough valid data to perform analysis after filtering. (Requires at least 2 records with MeanConcentration)"))
  }

  LS <- NULL
  options(digits = 4)

  if (length(unique(dataCounts$SampleWUnit)) == 1) {
    unit_label <- dataCounts$SampleWUnit[1]
    if (length(unique(dataCounts$SubCategory)) > 1) {
      modelConce <- lm(MeanConcentration ~ SubCategory - 1, data = dataCounts, weights = TotalUnitsTested)
      LSConce <- lsmeans::lsmeans(modelConce, ~ SubCategory)
      samples <- data.frame(table(dataCounts$SubCategory))
      LS <- cbind(as.data.frame(LSConce), no_records = samples$Freq)
      LS <- LS[, c("SubCategory", "lsmean", "SE", "no_records")]
      names(LS) <- c("Subcategory", paste("Mean in log per", unit_label), "Standard error", "no. records")
    } else {
      modelConce <- lm(MeanConcentration ~ 1, data = dataCounts, weights = TotalUnitsTested)
      fitted_vals <- predict(modelConce, se.fit = TRUE)
      LS <- data.frame(
        Subcategory = "All",
        Mean_in_log = round(fitted_vals$fit[1], 3),
        Standard_error = round(fitted_vals$se.fit[1], 3),
        no_records = nrow(dataCounts)
      )
      names(LS) <- c("Subcategory", paste("Mean in log per", unit_label), "Standard error", "no. records")
    }
  } else {
    if (length(unique(dataCounts$SubCategory)) > 1) {
      modelConce <- lm(MeanConcentration ~ SubCategory:SampleWUnit - 1, data = dataCounts, weights = TotalUnitsTested)
      LSConce <- lsmeans::lsmeans(modelConce, ~ SubCategory:SampleWUnit)
      samples <- data.frame(table(dataCounts$SubCategory, dataCounts$SampleWUnit))
      LS <- cbind(as.data.frame(LSConce), no_records = samples$Freq)
      LS <- LS[LS$no_records > 0, ]
      LS <- LS[, c("SubCategory", "SampleWUnit", "lsmean", "SE", "no_records")]
      names(LS) <- c("Subcategory", "Unit basis", "Mean in log/unit basis", "Standard error", "no. records")
    } else {
      modelConce <- lm(MeanConcentration ~ SampleWUnit - 1, data = dataCounts, weights = TotalUnitsTested)
      LSConce <- lsmeans::lsmeans(modelConce, ~ SampleWUnit)
      samples <- data.frame(table(dataCounts$SampleWUnit))
      LS <- cbind(as.data.frame(LSConce), no_records = samples$Freq)
      LS <- LS[, c("SampleWUnit", "lsmean", "SE", "no_records")]
      names(LS) <- c("Unit basis", "Mean in log/unit basis", "Standard error", "no. records")
    }
  }

  studies_ids <- data.frame(table(dataCounts$StudyID))$Var1
  individual_counts_summary <- "No individual counts are available"

  if ("Count_Max_i_1" %in% names(dataCounts)) {
    dataIndCounts <- dataCounts %>% filter(!is.na(Count_Max_i_1))
    if (nrow(dataIndCounts) > 0) {
      IndCountsObject <- data.frame(table(dataIndCounts$StudyID))
      summary_lines <- paste(
        IndCountsObject$Freq, 
        "record(s) provide(s) individual counts from study",
        IndCountsObject$Var1
      )
      individual_counts_summary <- paste(summary_lines, collapse = "; ")
    }
  }

  table_data <- list(
    metadata = list(
      table_title = "Summary table by mean concentration",
      columns = c("Subcategory", "Mean in log per g", "Standard error", "no. records")
    ),
    table = LS
  )

  cat("=== MULTILEVEL META ANALYSIS BY MEAN CONCENTRATION END ===\n", file = debug_file, append = TRUE)
  return(list(
    table_data = table_data,
    individual_counts_summary = individual_counts_summary,
    studies_ids = studies_ids,
    no_records = nrow(dataCounts),
    error = NULL
  ))
}