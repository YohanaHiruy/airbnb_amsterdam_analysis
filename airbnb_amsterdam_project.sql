-- ============================================================
-- PROJECT: Amsterdam Airbnb Market Analysis
-- DATA:    Inside Airbnb, Amsterdam listings (scraped 2026-09-17)
-- TOOL:    MySQL 8
-- GOAL:    Who controls the market, and how do hosts differ on
--          price, ratings and licensing?
-- AUTHOR: YOHANA HIRUY
-- ============================================================


-- ============================================================
-- STEP 1: CREATE DATABASE AND RAW (STAGING) TABLE
-- The raw table is never edited, so we can always rebuild.
-- Note: id is BIGINT because newer Airbnb ids exceed INT's limit
-- (this caused my first failed load).
-- ============================================================
CREATE DATABASE IF NOT EXISTS airbnb_amsterdam;
USE airbnb_amsterdam;

DROP TABLE IF EXISTS listings_raw;

CREATE TABLE listings_raw (
    id                                           BIGINT PRIMARY KEY,
    name                                         VARCHAR(255),
    host_id                                      BIGINT,
    host_name                                    VARCHAR(100),
    host_is_superhost                            CHAR(1),
    hosts_time_as_host_years                     INT,
    calculated_host_listings_count               INT,
    calculated_host_listings_count_entire_homes  INT,
    calculated_host_listings_count_private_rooms INT,
    neighbourhood_cleansed                       VARCHAR(80),
    latitude                                     DECIMAL(9,6),
    longitude                                    DECIMAL(9,6),
    property_type                                VARCHAR(80),
    room_type                                    VARCHAR(40),
    accommodates                                 INT,
    bathrooms_text                               VARCHAR(40),
    bedrooms                                     INT,
    beds                                         INT,
    n_amenities                                  INT,
    price                                        VARCHAR(20),   -- text like '$97.00', cleaned in step 3
    minimum_nights                               INT,
    maximum_nights                               INT,
    has_availability                             CHAR(1),
    availability_30                              INT,
    availability_90                              INT,
    availability_365                             INT,
    number_of_reviews                            INT,
    number_of_reviews_ltm                        INT,
    first_review                                 DATE,
    last_review                                  DATE,
    reviews_per_month                            DECIMAL(6,2),
    review_scores_rating                         DECIMAL(3,2),
    review_scores_accuracy                       DECIMAL(3,2),
    review_scores_cleanliness                    DECIMAL(3,2),
    review_scores_checkin                        DECIMAL(3,2),
    review_scores_communication                  DECIMAL(3,2),
    review_scores_location                       DECIMAL(3,2),
    review_scores_value                          DECIMAL(3,2),
    license                                      VARCHAR(60),
    estimated_occupancy_l365d                    INT,
    estimated_revenue_l365d                      DECIMAL(12,2)
);


-- ============================================================
-- STEP 2: LOAD THE TRIMMED CSV (90 columns REDUCED OR CUT DOWN to 41)
-- Needs local_infile enabled on server (SO I SET GLOBAL local_infile = 1;)
-- and OPT_LOCAL_INFILE=1 in the connection's Advanced settings.
-- Use forward slashes in the path.
-- ============================================================
LOAD DATA LOCAL INFILE 'C:/Users/Yonas/Desktop/listings_trimmed.csv'
INTO TABLE listings_raw
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES;

-- Latitude/longitude "Data truncated" notes are harmless (rounded to 6 decimals).

SELECT COUNT(*)                    AS total_rows,
       COUNT(price)                AS rows_with_price,       -- ~6039; the rest are missing
       COUNT(DISTINCT host_id)     AS distinct_hosts
FROM listings_raw;
-- EXPECTED TO SHOW 10612 ROWS

-- ============================================================
-- STEP 3: CLEAN - build listings_clean from listings_raw
-- Decisions:
--  * price '$97.00' (text) is converted to a number
--  * prices flagged, not deleted: ok / outlier (<30 or >1500) / missing
--  * hosts grouped by how many listings they run
--  * license grouped into three clear categories
-- ============================================================
DROP TABLE IF EXISTS listings_clean;

CREATE TABLE listings_clean AS
SELECT
    id, name, host_id, host_name,
    neighbourhood_cleansed AS neighbourhood,
    latitude, longitude,
    property_type, room_type, accommodates, bedrooms, beds, n_amenities,
    price_eur,

    CASE WHEN price_eur IS NULL THEN 'missing'
         WHEN price_eur < 30 OR price_eur > 1500 THEN 'outlier'
         ELSE 'ok' END AS price_flag,

    CASE WHEN calculated_host_listings_count = 1 THEN 'Single'
         WHEN calculated_host_listings_count <= 5 THEN 'Small (2-5)'
         ELSE 'Pro (6+)' END AS host_type,

    CASE WHEN license IS NULL OR TRIM(license) = '' THEN 'No license'
         WHEN LOWER(TRIM(license)) = 'exempt' THEN 'Exempt'
         ELSE 'Has license number' END AS license_status,

    availability_365, number_of_reviews, number_of_reviews_ltm,
    review_scores_rating, review_scores_value,
    estimated_occupancy_l365d, estimated_revenue_l365d
FROM (
    SELECT r.*,
           CAST(REPLACE(REPLACE(price, '$', ''), ',', '') AS DECIMAL(10,2)) AS price_eur
    FROM listings_raw r
) t;

ALTER TABLE listings_clean ADD PRIMARY KEY (id);

-- Check the cleaning
SELECT price_flag,     COUNT(*) AS listings FROM listings_clean GROUP BY price_flag;
SELECT host_type,      COUNT(*) AS listings FROM listings_clean GROUP BY host_type;
SELECT license_status, COUNT(*) AS listings FROM listings_clean GROUP BY license_status;


-- ============================================================
-- STEP 4: ANALYSIS
-- Rule: price analysis uses price_flag = 'ok' only.
-- ============================================================

-- ------------------------------------------------------------
-- ANALYSIS QUESTIONS
-- Q1. Which neighbourhoods are most expensive, and do they earn
--     better reviews?
-- ------------------------------------------------------------
WITH ranked AS (
    SELECT neighbourhood, price_eur,
           ROW_NUMBER() OVER (PARTITION BY neighbourhood ORDER BY price_eur) AS rn,
           COUNT(*)     OVER (PARTITION BY neighbourhood)                    AS cnt
    FROM listings_clean
    WHERE price_flag = 'ok'
),
medians AS (
    SELECT neighbourhood, AVG(price_eur) AS median_price
    FROM ranked
    WHERE rn IN (FLOOR((cnt + 1) / 2), CEIL((cnt + 1) / 2))
    GROUP BY neighbourhood
),
stats AS (
    SELECT neighbourhood,
           COUNT(*)                  AS listings,
           AVG(review_scores_rating) AS avg_rating,
           AVG(review_scores_value)  AS avg_value_score
    FROM listings_clean
    WHERE price_flag = 'ok'
    GROUP BY neighbourhood
    HAVING COUNT(*) >= 50                 -- ignore tiny samples
)
SELECT s.neighbourhood, s.listings,
       ROUND(m.median_price, 0)   AS median_price_eur,
       ROUND(s.avg_rating, 2)     AS avg_rating,
       ROUND(s.avg_value_score, 2) AS avg_value_score
FROM stats s
JOIN medians m ON m.neighbourhood = s.neighbourhood
ORDER BY m.median_price DESC;
-- Finding: De Pijp is highest (~333 EUR); ratings barely vary (4.75 to 4.88).

-- ------------------------------------------------------------
-- Q2. Single hosts vs multi-listing hosts
-- ------------------------------------------------------------
SELECT host_type,
       COUNT(*)                            AS listings,
       ROUND(AVG(price_eur), 0)            AS avg_price_eur,
       ROUND(AVG(review_scores_rating), 2) AS avg_rating,
       ROUND(AVG(availability_365), 0)     AS avg_days_available
FROM listings_clean
WHERE price_flag = 'ok'
GROUP BY host_type;
-- Finding: Single hosts charge most (~363) with best ratings (4.88);
-- Pro hosts (6+) charge ~238 with lower ratings (4.63).

-- Share of ALL listings by host type
SELECT host_type,
       COUNT(*) AS listings,
       ROUND(COUNT(*) * 100 / SUM(COUNT(*)) OVER (), 1) AS pct_of_listings
FROM listings_clean
GROUP BY host_type;

-- ------------------------------------------------------------
-- Q3. Licensed vs unlicensed listings
-- ------------------------------------------------------------
SELECT license_status,
       COUNT(*)                            AS listings,
       ROUND(AVG(price_eur), 0)            AS avg_price_eur,
       ROUND(AVG(review_scores_rating), 2) AS avg_rating,
       ROUND(AVG(availability_365), 0)     AS avg_days_available
FROM listings_clean
WHERE price_flag = 'ok'
GROUP BY license_status;
-- Finding: licensed ~346 EUR / 4.87; exempt ~257 / 4.60;
-- no license ~221 EUR and only ~60 days available per year.

-- ------------------------------------------------------------
-- Q4. Revenue concentration: splitting earning hosts into 10 equal groups
-- ------------------------------------------------------------
WITH host_rev AS (
    SELECT host_id, SUM(estimated_revenue_l365d) AS revenue
    FROM listings_clean
    GROUP BY host_id
    HAVING SUM(estimated_revenue_l365d) > 0
),
ranked AS (
    SELECT host_id, revenue,
           NTILE(10) OVER (ORDER BY revenue DESC) AS decile   -- 1 = top 10% earners
    FROM host_rev
)
SELECT decile,
       COUNT(*)                                                 AS hosts,
       ROUND(SUM(revenue))                                      AS revenue_eur,
       ROUND(SUM(revenue) * 100 / SUM(SUM(revenue)) OVER (), 1) AS pct_of_total_revenue
FROM ranked
GROUP BY decile
ORDER BY decile;
-- Finding: top 10% of earning hosts take ~45% of estimated revenue.

-- ============================================================
-- LIMITATIONS
--  * Prices are a single-date quote (late May 2027, EUR), likely peak season
--  * 43% of listings have no price (mostly unavailable listings)
--  * Revenue/occupancy are Inside Airbnb estimates, not actual bookings
-- ============================================================