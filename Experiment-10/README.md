# Experiment 10: Query Optimization and Rewriting

## Aim
Generate a dataset with at least 10,000 rows, write five slow queries exhibiting common SQL anti-patterns, analyze them using `EXPLAIN`, optimize them via indexing and query rewriting, and compare execution plans and timings before and after optimization.

---

## Files in this Directory
- `query_optimization.sql`: Complete, self-contained, run-ready script for online MySQL compilers (e.g., OneCompiler, DB Fiddle) and local MySQL. Generates 10,000 rows in `Sales_Data`, inspects `EXPLAIN` plans for all five slow/optimized query pairs, adds supporting indexes, and outputs a microsecond before/after timing table.

---

## Contents of `query_optimization.sql`

1. **Dataset Generation (10,000 Rows):**
   - Creates `Sales_Data(txn_id, customer_id, amount, category, txn_date)`.
   - Uses a bounded recursive digit CTE (`digits` $\rightarrow$ `numbers` cross join) to insert 10,000 deterministic rows spanning 1,000 customers, 20 categories (~5% selectivity per category), and 10 years of dates (`2017`–`2026`).
   - Adds baseline single-column indexes (`idx_cust`, `idx_cat`, `idx_date`) so anti-patterns that bypass existing indexes can be clearly demonstrated.

2. **Five Slow Queries & Optimizations:**

| # | Anti-Pattern (Slow) | Optimization (Index + Rewrite) | Execution Plan Improvement |
| :--- | :--- | :--- | :--- |
| **1** | `category LIKE '%tronics%'` (leading wildcard) | Rewrite to prefix `category LIKE 'Electro%'` using `idx_cat` | `ALL` (10,000 rows) $\rightarrow$ `range` (~500 rows) |
| **2** | `customer_id IN (SELECT ... WHERE amount > 980)` | Add `idx_amt_cust(amount, customer_id)` and rewrite to `INNER JOIN (SELECT DISTINCT ...)` | Eliminates 10,000-row scan in subquery via covering `range` scan + `ref` join |
| **3** | `YEAR(txn_date) = 2023` (non-SARGable function) | Rewrite to `txn_date >= '2023-01-01' AND txn_date <= '2023-12-31'` using `idx_date` | `ALL` (10,000 rows) $\rightarrow$ `range` (~1,000 rows) |
| **4** | `category = 'Clothing' OR customer_id = 50` | Rewrite using mutually exclusive `UNION ALL` branches | Replaces `ALL` / `index_merge` with independent `ref` lookups on `idx_cat` & `idx_cust` |
| **5** | `GROUP BY category ORDER BY SUM(amount) DESC` unindexed | Create covering composite index `idx_cat_amt(category, amount)` | Shifts table scan `ALL` $\rightarrow$ covering `index` scan (`Using index`) without heap lookups |

3. **Before vs. After Execution Timing:**
   - Records microsecond durations around every slow and optimized query pair via `SYSDATE(6)` and `TIMESTAMPDIFF(MICROSECOND, ...)` and prints a consolidated comparison table.

---

## Online Compiler Usage
1. Open an online MySQL compiler (such as [OneCompiler MySQL](https://onecompiler.com/mysql) or [DB Fiddle](https://www.db-fiddle.com/)).
2. Copy and paste the entire contents of `query_optimization.sql` into the editor.
3. Click **Run** to execute all 10 `EXPLAIN` analyses, query rewrites, and view the before/after execution timing comparison.
