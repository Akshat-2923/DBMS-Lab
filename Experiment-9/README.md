# Experiment 9: Query Performance and Indexing

## Aim
Create a `Railway_Booking` table with at least 5,000 records, benchmark query performance before and after creating single-column and composite indexes, and use `EXPLAIN` to compare execution plans.

---

## Files in this Directory
- `indexing_and_performance.sql`: Complete, self-contained, run-ready script for online MySQL compilers (e.g., OneCompiler, DB Fiddle) and local MySQL. Generates 5,000 railway booking rows, runs `EXPLAIN` and microsecond benchmarks across unindexed, single-index, and composite-index stages, and outputs a comparative timing summary.

---

## Contents of `indexing_and_performance.sql`
1. **Schema & 5,000-Row Data Generation:**
   - Creates `Railway_Booking(pnr, train_no, passenger_name, journey_date, source, destination, status)` with `pnr` as the `PRIMARY KEY`.
   - Uses a bounded recursive digit CTE (`digits` $\rightarrow$ `numbers` cross join) to insert 5,000 deterministic records across 50 train numbers (`12000`–`12049`) and 30 journey dates (`2024-01-01`–`2024-01-30`) without exceeding MySQL's default `cte_max_recursion_depth` (`1000`).
2. **Stage 1 — Baseline (No Secondary Index):**
   - Benchmarks `WHERE train_no = 12015 AND journey_date = '2024-01-16'`.
   - `EXPLAIN` shows `type = ALL`, `key = NULL`, `rows = 5000`, `Extra = Using where` (full table scan).
3. **Stage 2 — Single-Column Index (`idx_train`):**
   - Creates `CREATE INDEX idx_train ON Railway_Booking(train_no);`.
   - `EXPLAIN` shifts to `type = ref`, `key = idx_train`, `rows ≈ 100`, `Extra = Using where` (filters remaining rows by `journey_date` after index lookup).
4. **Stage 3 — Composite Index (`idx_train_date`):**
   - Creates `CREATE INDEX idx_train_date ON Railway_Booking(train_no, journey_date);`.
   - `EXPLAIN` shifts to `type = ref`, `key = idx_train_date`, `ref = const,const`, `rows = 34`, `filtered = 100.00` (direct composite B-Tree lookup matching exact rows).
5. **Summary & Timing Comparison:**
   - Captures elapsed execution time in microseconds using `SYSDATE(6)` and `TIMESTAMPDIFF(MICROSECOND, ...)` across all three stages alongside `SHOW INDEX FROM Railway_Booking;`.

---

## Execution Plan Progression

| Stage | Index Used | `type` | Estimated `rows` | `filtered` | Behavior |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **1. No Index** | `NULL` | `ALL` | `5000` | `1.00%` | Scans every row in the clustered table |
| **2. Single Index** | `idx_train` | `ref` | `100` | `10.00%` | Narrowed to one train; still filters `journey_date` |
| **3. Composite Index** | `idx_train_date` | `ref` | `34` | `100.00%` | Directly locates exact `(train_no, journey_date)` matches |

---

## Optional Deep Timing (`EXPLAIN ANALYZE`)
On MySQL 8.0.18+ local instances, you can inspect the full tree iterator costs and actual timing by running:
```sql
EXPLAIN ANALYZE
SELECT * FROM Railway_Booking
WHERE train_no = 12015 AND journey_date = '2024-01-16';
```

---

## Online Compiler Usage
1. Open an online MySQL compiler (such as [OneCompiler MySQL](https://onecompiler.com/mysql) or [DB Fiddle](https://www.db-fiddle.com/)).
2. Copy and paste the entire contents of `indexing_and_performance.sql` into the editor.
3. Click **Run** to generate the 5,000 bookings and compare all three `EXPLAIN` plans and timings.
