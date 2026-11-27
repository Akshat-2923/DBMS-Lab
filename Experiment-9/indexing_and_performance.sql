-- Experiment 9: Query Performance and Indexing (Railway Booking - 5,000 Records)
-- Compatible with MySQL 8.0+ (OneCompiler, DB Fiddle, and local MySQL)

DROP TABLE IF EXISTS Railway_Booking;

CREATE TABLE Railway_Booking (
    pnr BIGINT PRIMARY KEY,
    train_no INT NOT NULL,
    passenger_name VARCHAR(50) NOT NULL,
    journey_date DATE NOT NULL,
    source VARCHAR(50) NOT NULL,
    destination VARCHAR(50) NOT NULL,
    status VARCHAR(20) NOT NULL
);

-- Generate 5,000 deterministic mock records using a bounded recursive CTE (depth = 10)
-- so it never exceeds MySQL's default cte_max_recursion_depth (1000).
INSERT INTO Railway_Booking (pnr, train_no, passenger_name, journey_date, source, destination, status)
WITH RECURSIVE digits AS (
    SELECT 0 AS d
    UNION ALL
    SELECT d + 1 FROM digits WHERE d < 9
),
numbers AS (
    SELECT (d4.d * 1000 + d3.d * 100 + d2.d * 10 + d1.d + 1) AS n
    FROM digits d1
    CROSS JOIN digits d2
    CROSS JOIN digits d3
    CROSS JOIN digits d4
)
SELECT
    1000000000 + n,
    12000 + (n % 50),                                  -- 50 distinct trains (12000..12049)
    CONCAT('Passenger_', n),
    DATE_ADD('2024-01-01', INTERVAL (n % 30) DAY),     -- Spread across 30 journey dates
    'Station_A',
    'Station_B',
    CASE WHEN n % 5 = 0 THEN 'WL' ELSE 'CNF' END
FROM numbers
WHERE n <= 5000
ORDER BY n;

ANALYZE TABLE Railway_Booking;

SELECT COUNT(*) AS total_bookings FROM Railway_Booking;

-- ============================================================================
-- Stage 1: Benchmark Without Secondary Indexes (Full Table Scan)
-- ============================================================================
EXPLAIN
SELECT *
FROM Railway_Booking
WHERE train_no = 12015 AND journey_date = '2024-01-16';

SET @t_start = SYSDATE(6);
SELECT COUNT(status) AS stage1_matching_rows
FROM Railway_Booking
WHERE train_no = 12015 AND journey_date = '2024-01-16';
SET @t_no_index_us = TIMESTAMPDIFF(MICROSECOND, @t_start, SYSDATE(6));

-- ============================================================================
-- Stage 2: Single-Column Index on train_no
-- ============================================================================
CREATE INDEX idx_train ON Railway_Booking(train_no);
ANALYZE TABLE Railway_Booking;

EXPLAIN
SELECT *
FROM Railway_Booking
WHERE train_no = 12015 AND journey_date = '2024-01-16';

SET @t_start = SYSDATE(6);
SELECT COUNT(status) AS stage2_matching_rows
FROM Railway_Booking
WHERE train_no = 12015 AND journey_date = '2024-01-16';
SET @t_single_index_us = TIMESTAMPDIFF(MICROSECOND, @t_start, SYSDATE(6));

-- ============================================================================
-- Stage 3: Composite Index on (train_no, journey_date)
-- ============================================================================
CREATE INDEX idx_train_date ON Railway_Booking(train_no, journey_date);
ANALYZE TABLE Railway_Booking;

EXPLAIN
SELECT *
FROM Railway_Booking
WHERE train_no = 12015 AND journey_date = '2024-01-16';

SET @t_start = SYSDATE(6);
SELECT COUNT(status) AS stage3_matching_rows
FROM Railway_Booking
WHERE train_no = 12015 AND journey_date = '2024-01-16';
SET @t_composite_index_us = TIMESTAMPDIFF(MICROSECOND, @t_start, SYSDATE(6));

-- Inspect created indexes and sample matching bookings
SHOW INDEX FROM Railway_Booking;

SELECT pnr, train_no, passenger_name, journey_date, status
FROM Railway_Booking
WHERE train_no = 12015 AND journey_date = '2024-01-16'
ORDER BY pnr
LIMIT 10;

-- Execution time comparison across indexing stages
SELECT '1. No Secondary Index (Full Table Scan)' AS benchmark_stage, @t_no_index_us AS elapsed_microseconds
UNION ALL
SELECT '2. Single Index (idx_train)', @t_single_index_us
UNION ALL
SELECT '3. Composite Index (idx_train_date)', @t_composite_index_us;
