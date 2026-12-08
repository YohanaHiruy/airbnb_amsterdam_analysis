# Amsterdam Airbnb Market Analysis (MySQL + Power BI)

**Who really controls Amsterdam's Airbnb market, and how do hosts differ on price, ratings and licensing?**

<img src="dashboard%20(4).png" alt="Power BI dashboard of the Amsterdam Airbnb market" width="100%">

## Dataset
- Source: [Inside Airbnb](https://insideairbnb.com/get-the-data/), Amsterdam listings, scraped 2026-09-17
- 10,612 listings. I trimmed the original 90 columns down to 41 relevant ones (`listings_trimmed.csv`).
- Data is released under a Creative Commons license. Credit: Inside Airbnb.

## Tools
MySQL 8 (cleaning and analysis), Power BI (dashboard, DAX measures), GitHub

## Business questions
1. Which neighbourhoods are most expensive, and do they earn better reviews?
2. How do single-listing hosts differ from multi-listing hosts?
3. Do licensed listings behave differently from unlicensed ones?
4. How concentrated is revenue among hosts?

## Method
1. **Load:** imported the trimmed CSV into a staging table (`listings_raw`) and kept it untouched.
2. **Clean:** built `listings_clean` with SQL.
   - Converted price from text (`$97.00`) to a number.
   - Flagged prices as `ok`, `outlier` (under 30 or over 1,500) or `missing` instead of deleting rows.
   - Grouped hosts by listing count (Single, Small 2-5, Pro 6+).
   - Grouped license data into Has license number, Exempt and No license.
3. **Analyze:** SQL using `GROUP BY`, `CASE`, window functions (median price) and `NTILE`.
4. **Visualize:** Power BI dashboard connected to MySQL, with DAX measures (`CALCULATE`, `MEDIAN`, `DIVIDE`). Dashboard totals reconcile with the SQL results.

## Key findings
- **Prices:** De Pijp has the highest median price (about 332 EUR), then De Baarsjes - Oud-West (319) and Zuid (315). Ratings barely differ between neighbourhoods (4.75 to 4.88).
- **Hosts:** Single-listing hosts are 81% of listings and charge the most (average 363 EUR, rating 4.88). Professional hosts with 6+ listings are 6% of listings, charge about a third less (238 EUR) and have lower ratings (4.63).
- **Licensing:** Listings with a license number average 346 EUR and a 4.87 rating. Listings with no license are available only about 60 days a year, against 158 for licensed ones.
- **Revenue:** Professional hosts (6+) earn about 13% of estimated revenue, and single hosts about 63%. The data does not support the idea that a few big operators dominate.

## Limitations
- Prices are a single-date quote (late May 2027, in EUR), so they likely reflect peak season.
- 43% of listings have no price (mostly listings with no availability), so price analysis covers about 6,000 listings.
- Revenue and occupancy are Inside Airbnb estimates, not actual bookings.
- A few license numbers are obvious placeholders.

Author: [Yohana Hiruy] | [linkedin.com/in/yohanahiruy]
