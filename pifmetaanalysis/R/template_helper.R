#' Function to determine the last data release date string based on today's date
get_last_data_release_str <- function(today = Sys.Date()) {
  # Set release dates for current year
  current_year <- as.integer(format(today, "%Y"))
  prev_year <- current_year - 1
  
  PIF_RELEASE_DATE_1 <- as.Date(sprintf("%d-07-15", current_year))
  PIF_RELEASE_DATE_2 <- as.Date(sprintf("%d-12-31", current_year))

  if (today == PIF_RELEASE_DATE_1) {
    # Today is July 15: use Dec 31, previous year
    return(sprintf("Dezember 31, %d", prev_year))
  } else if (today > PIF_RELEASE_DATE_1) {
    # Today after July 15: use July 15, current year
    return(sprintf("July 15, %d", current_year))
  } else {
    # Today before July 15: use Dec 31, previous year
    return(sprintf("Dezember 31, %d", prev_year))
  }
}