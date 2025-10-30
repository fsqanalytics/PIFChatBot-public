#' Generate visualization word cloud statistics for pathogen data
#'
#' Generate food word cloud image
#' @param data Data frame with a 'Label' column
#' @return binary PNG
generate_food_wordcloud <- function(data) {
  debug_file <- file.path("logs", "api.log")
  cat("=== VISUALIZATION STATISTICS FOOD WORDCLOUD ===\n", file = debug_file, append = TRUE)

  # Debug: Save input structure
  cat("Input class:",
      class(data),
      "\n",
      file = debug_file,
      append = TRUE)
  cat("Input structure:\n", file = debug_file, append = TRUE)
  capture.output(str(data), file = debug_file, append = TRUE)

  # Preprocess text
  text <- toString(data$Label)
  mooncloud <- Corpus(VectorSource(text))
  toSpace <- content_transformer(function (x , pattern ) gsub(pattern, " ", x))
  mooncloud <- tm_map(mooncloud, toSpace, "'")   # Remove apostrophes
  mooncloud <- tm_map(mooncloud, removeWords, c("blood", "samples", "sample", "NA", "food","product","and","var","slaughter", "slaughterhouse", "slaughterhouses", "farm", "farms"))
  mooncloud <- tm_map(mooncloud, stripWhitespace)
  mooncloud <- tm_map(mooncloud, content_transformer(tolower))
  mooncloud <- tm_map(mooncloud, removeWords, stopwords("english"))
  mooncloud <- tm_map(mooncloud, removePunctuation)
  mooncloud <- tm_map(mooncloud, removeNumbers)
  mooncloud <- tm_map(mooncloud, PlainTextDocument)

  # Save word cloud to temporary file
  tmp <- tempfile(fileext = ".png")
  png(tmp, width = 600, height = 600, res = 120)  # Set image dimensions
  wordcloud(mooncloud,
            scale = c(5, 0.6),
            max.words = 70,
            random.order = FALSE,
            rot.per = 0.35,
            use.r.layout=TRUE,
            colors = brewer.pal(8, "Dark2"))
  dev.off()

  # Return as binary PNG
  readBin(tmp, "raw", file.info(tmp)$size)
}


#' Generate analytical methods word cloud image
#' @param data Data frame with 'EssayDet'or 'EssayEnum' columns
#' @return binary PNG
generate_analytical_methods_wordcloud <- function(data) {
  debug_file <- file.path("logs", "api.log")
  cat("=== VISUALIZATION STATISTICS ANALYTICAL METHODS WORDCLOUD ===\n", file = debug_file, append = TRUE)

  # Debug: Save input structure
  cat("Input class:",
      class(data),
      "\n",
      file = debug_file,
      append = TRUE)
  cat("Input structure:\n", file = debug_file, append = TRUE)
  capture.output(str(data), file = debug_file, append = TRUE)

  text <- toString(c(data$Prevalence_EssayDet, data$Count_EssayEnum))
  mooncloud <- Corpus(VectorSource(text))
  toSpace <- content_transformer(function(x, pattern) gsub(pattern, " ", x))
  mooncloud <- tm_map(mooncloud, toSpace, "'")
  mooncloud <- tm_map(mooncloud, toSpace, ",")
  removeParens <- content_transformer(function(x) gsub("\\(|\\)", "", x))
  mooncloud <- tm_map(mooncloud, removeParens)
  mooncloud <- tm_map(mooncloud, content_transformer(tolower))
  mooncloud <- tm_map(mooncloud, removeWords, stopwords("english"))
  mooncloud <- tm_map(mooncloud, removeWords, c("blood", "other", "na", "test"))
  mooncloud <- tm_map(mooncloud, stripWhitespace)
  mooncloud <- tm_map(mooncloud, PlainTextDocument)

  # Save word cloud to temporary file
  tmp <- tempfile(fileext = ".png")
  png(tmp, width = 600, height = 600, res = 120)  # Set image dimensions
  wordcloud(mooncloud,
            scale = c(5, 0.6),
            max.words = 70,
            random.order = FALSE,
            rot.per = 0.35,
            use.r.layout=TRUE,
            colors = brewer.pal(8, "Dark2"))
  dev.off()

  # Return as binary PNG
  cat("=== VISUALIZATION STATISTICS ANALYTICAL METHODS WORDCLOUD END ===\n", file = debug_file, append = TRUE)
  readBin(tmp, "raw", file.info(tmp)$size)
}
