-- Experiment 10: Query Optimization and Rewriting (10,000 Rows)
-- Compatible with MySQL 8.0+ (OneCompiler, DB Fiddle, and local MySQL)

DROP TABLE IF EXISTS Sales_Data;

CREATE TABLE Sales_Data (
    txn_id INT PRIMARY KEY AUTO_INCREMENT,
    customer_id INT NOT NULL,
    amount DECIMAL(10,2) NOT NULL,
    category VARCHAR(50) NOT NULL,
    txn_date DATE NOT NULL
);

-- Generate 10,000 deterministic rows using a bounded recursive CTE (depth = 10)
-- spanning 1,000 customers, 20 categories (~5% each), and 10 years of dates (~10% per year).
INSERT INTO Sales_Data (customer_id, amount, category, txn_date)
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
    (n % 1000) + 1,
    ROUND(50 + ((n * 73) % 950) + ((n % 99) / 100.0), 2),
    CASE (n % 20)
        WHEN 0  THEN 'Electronics'
        WHEN 1  THEN 'Clothing'
        WHEN 2  THEN 'Groceries'
        WHEN 3  THEN 'Footwear'
        WHEN 4  THEN 'Books'
        WHEN 5  THEN 'Furniture'
        WHEN 6  THEN 'Appliances'
        WHEN 7  THEN 'Sports'
        WHEN 8  THEN 'Beauty'
        WHEN 9  THEN 'Toys'
        WHEN 10 THEN 'Stationery'
        WHEN 11 THEN 'Jewelry'
        WHEN 12 THEN 'Automotive'
        WHEN 13 THEN 'Gardening'
        WHEN 14 THEN 'Hardware'
        WHEN 15 THEN 'Kitchenware'
        WHEN 16 THEN 'Luggage'
        WHEN 17 THEN 'Pet Supplies'
        WHEN 18 THEN 'Musical Gear'
        ELSE 'Office Tech'
    END,
    DATE_ADD('2017-01-01', INTERVAL (n % 3650) DAY)
FROM numbers
WHERE n <= 10000
ORDER BY n;

-- Baseline single-column indexes used to illustrate index-bypassing anti-patterns
CREATE INDEX idx_cust ON Sales_Data(customer_id);
CREATE INDEX idx_cat  ON Sales_Data(category);
CREATE INDEX idx_date ON Sales_Data(txn_date);

ANALYZE TABLE Sales_Data;

SELECT COUNT(*) AS total_sales_rows FROM Sales_Data;

-- ============================================================================
-- QUERY 1: Leading Wildcard vs Prefix Search
-- ============================================================================
-- Slow (cannot use idx_cat B-Tree because of leading '%')
EXPLAIN
SELECT * FROM Sales_Data WHERE category LIKE '%tronics%';

SET @t0 = SYSDATE(6);
SELECT COUNT(amount) AS q1_slow_count FROM Sales_Data WHERE category LIKE '%tronics%';
SET @q1_slow_us = TIMESTAMPDIFF(MICROSECOND, @t0, SYSDATE(6));

-- Optimized (leading prefix enables B-Tree range scan on idx_cat)
EXPLAIN
SELECT * FROM Sales_Data WHERE category LIKE 'Electro%';

SET @t0 = SYSDATE(6);
SELECT COUNT(amount) AS q1_fast_count FROM Sales_Data WHERE category LIKE 'Electro%';
SET @q1_fast_us = TIMESTAMPDIFF(MICROSECOND, @t0, SYSDATE(6));

-- ============================================================================
-- QUERY 2: Unindexed IN Subquery vs Indexed INNER JOIN
-- ============================================================================
-- Slow (inner subquery scans all 10,000 rows because amount is unindexed)
EXPLAIN
SELECT *
FROM Sales_Data
WHERE customer_id IN (
    SELECT customer_id FROM Sales_Data WHERE amount > 980
);

SET @t0 = SYSDATE(6);
SELECT COUNT(amount) AS q2_slow_count
FROM Sales_Data
WHERE customer_id IN (
    SELECT customer_id FROM Sales_Data WHERE amount > 980
);
SET @q2_slow_us = TIMESTAMPDIFF(MICROSECOND, @t0, SYSDATE(6));

-- Optimized: add covering index on (amount, customer_id) and rewrite IN to INNER JOIN
CREATE INDEX idx_amt_cust ON Sales_Data(amount, customer_id);
ANALYZE TABLE Sales_Data;

EXPLAIN
SELECT s1.*
FROM Sales_Data s1
INNER JOIN (
    SELECT DISTINCT customer_id
    FROM Sales_Data
    WHERE amount > 980
) s2 ON s1.customer_id = s2.customer_id;

SET @t0 = SYSDATE(6);
SELECT COUNT(s1.amount) AS q2_fast_count
FROM Sales_Data s1
INNER JOIN (
    SELECT DISTINCT customer_id
    FROM Sales_Data
    WHERE amount > 980
) s2 ON s1.customer_id = s2.customer_id;
SET @q2_fast_us = TIMESTAMPDIFF(MICROSECOND, @t0, SYSDATE(6));

-- ============================================================================
-- QUERY 3: Function on Indexed Column vs SARGable Date Range
-- ============================================================================
-- Slow (wrapping txn_date in YEAR() bypasses idx_date)
EXPLAIN
SELECT * FROM Sales_Data WHERE YEAR(txn_date) = 2023;

SET @t0 = SYSDATE(6);
SELECT COUNT(amount) AS q3_slow_count FROM Sales_Data WHERE YEAR(txn_date) = 2023;
SET @q3_slow_us = TIMESTAMPDIFF(MICROSECOND, @t0, SYSDATE(6));

-- Optimized (SARGable range predicate utilizes idx_date)
EXPLAIN
SELECT * FROM Sales_Data WHERE txn_date >= '2023-01-01' AND txn_date <= '2023-12-31';

SET @t0 = SYSDATE(6);
SELECT COUNT(amount) AS q3_fast_count FROM Sales_Data WHERE txn_date >= '2023-01-01' AND txn_date <= '2023-12-31';
SET @q3_fast_us = TIMESTAMPDIFF(MICROSECOND, @t0, SYSDATE(6));

-- ============================================================================
-- QUERY 4: OR Across Different Columns vs UNION ALL
-- ============================================================================
-- Slow (OR across two different indexed columns forces scan or index_merge overhead)
EXPLAIN
SELECT * FROM Sales_Data WHERE category = 'Clothing' OR customer_id = 50;

SET @t0 = SYSDATE(6);
SELECT COUNT(amount) AS q4_slow_count FROM Sales_Data WHERE category = 'Clothing' OR customer_id = 50;
SET @q4_slow_us = TIMESTAMPDIFF(MICROSECOND, @t0, SYSDATE(6));

-- Optimized (UNION ALL utilizes idx_cat and idx_cust separately with mutual exclusion)
EXPLAIN
SELECT * FROM Sales_Data WHERE category = 'Clothing'
UNION ALL
SELECT * FROM Sales_Data WHERE customer_id = 50 AND category != 'Clothing';

SET @t0 = SYSDATE(6);
SELECT COUNT(amount) AS q4_fast_count
FROM (
    SELECT amount FROM Sales_Data WHERE category = 'Clothing'
    UNION ALL
    SELECT amount FROM Sales_Data WHERE customer_id = 50 AND category != 'Clothing'
) AS combined;
SET @q4_fast_us = TIMESTAMPDIFF(MICROSECOND, @t0, SYSDATE(6));

-- ============================================================================
-- QUERY 5: Unindexed Grouping & Sorting vs Covering Composite Index
-- ============================================================================
-- Slow (full table scan with temporary table and filesort)
EXPLAIN
SELECT category, SUM(amount) AS total_amount
FROM Sales_Data
GROUP BY category
ORDER BY total_amount DESC;

SET @t0 = SYSDATE(6);
SELECT category, SUM(amount) AS total_amount
FROM Sales_Data
GROUP BY category
ORDER BY total_amount DESC;
SET @q5_slow_us = TIMESTAMPDIFF(MICROSECOND, @t0, SYSDATE(6));

-- Optimized: create covering composite index on (category, amount)
CREATE INDEX idx_cat_amt ON Sales_Data(category, amount);
ANALYZE TABLE Sales_Data;

EXPLAIN
SELECT category, SUM(amount) AS total_amount
FROM Sales_Data
GROUP BY category
ORDER BY total_amount DESC;

SET @t0 = SYSDATE(6);
SELECT category, SUM(amount) AS total_amount
FROM Sales_Data
GROUP BY category
ORDER BY total_amount DESC;
SET @q5_fast_us = TIMESTAMPDIFF(MICROSECOND, @t0, SYSDATE(6));

-- ============================================================================
-- Execution Time Comparison Summary (Microseconds)
-- ============================================================================
SELECT 'Query 1: Leading Wildcard -> Prefix Search' AS query_case, @q1_slow_us AS before_us, @q1_fast_us AS after_us
UNION ALL
SELECT 'Query 2: IN Subquery -> Indexed INNER JOIN', @q2_slow_us, @q2_fast_us
UNION ALL
SELECT 'Query 3: YEAR(txn_date) -> Range Predicate', @q3_slow_us, @q3_fast_us
UNION ALL
SELECT 'Query 4: Cross-Column OR -> UNION ALL', @q4_slow_us, @q4_fast_us
UNION ALL
SELECT 'Query 5: Unindexed GROUP/ORDER -> Covering Index', @q5_slow_us, @q5_fast_us;
