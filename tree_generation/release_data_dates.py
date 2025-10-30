from datetime import datetime, timedelta

# RELEASE DATES
PIF_RELEASE_DATE_1 = "07-15"
PIF_RELEASE_DATE_2 = "12-31"

def get_release_date(release_date):
    month, day = map(int, release_date.split('-'))
    current_year = datetime.utcnow().year
    # Return date in UTC format
    return datetime(current_year, month, day, 23, 59, 59)

def get_filter_max_date():
    date1 = get_release_date(PIF_RELEASE_DATE_1)
    date2 = get_release_date(PIF_RELEASE_DATE_2)
    current_date = datetime.utcnow()

    # IF current_date matches the month and day of date2
    if current_date.month == date2.month and current_date.day == date2.day:
        return date2

    # IF (current_date >= 07/15 (date1)) -> return data until date1 (07/15)
    elif (current_date.month > date1.month or
          (current_date.month == date1.month and current_date.day >= date1.day)):
        return date1

    else:
        # IF (current_date < 07/15 (date1)) -> return data until date2 of last year
        date2 = date2.replace(year=date2.year - 1)
        return date2