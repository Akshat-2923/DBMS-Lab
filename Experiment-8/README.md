# Experiment 8: Transaction Management and Concurrency Control

## Aim
Implement banking-style transactions using `BEGIN`, `COMMIT`, `ROLLBACK`, and `SAVEPOINT`, simulate partial failures, and demonstrate transaction isolation levels and concurrency anomalies using two concurrent database sessions.

---

## Files in this Directory
- `transactions_and_concurrency.sql`: Complete, self-contained, run-ready script for online MySQL compilers (e.g., OneCompiler, DB Fiddle) and local MySQL. Sets up the `Accounts` table, demonstrates `START TRANSACTION`/`BEGIN`, `SAVEPOINT`, `ROLLBACK TO SAVEPOINT`, full `ROLLBACK`, `COMMIT`, isolation level inspection, and includes two-session concurrency walkthroughs.

---

## Contents of `transactions_and_concurrency.sql`
1. **Schema & Data Setup:** Idempotently recreates the `Accounts` table (`account_id`, `customer_name`, `balance` with `CHECK (balance >= 0)`) and populates three sample customer accounts (`Alice`: 5000.00, `Bob`: 3000.00, `Charlie`: 2000.00).
2. **Part A — Partial Failure Recovery with `SAVEPOINT`:**
   - Starts a transaction and debits `1000.00` from Alice (`101`).
   - Creates `SAVEPOINT sp_after_debit`.
   - Simulates a partial failure by attempting to credit an invalid account (`999`), resulting in `0` updated rows.
   - Executes `ROLLBACK TO SAVEPOINT sp_after_debit` to undo only the failed step while preserving Alice's debit.
   - Credits valid recipient Bob (`102`) with `1000.00` and finalizes via `COMMIT`.
3. **Part B — Full Transaction `ROLLBACK`:**
   - Starts a transaction with `BEGIN`, deducts `500.00` from Charlie (`103`), verifies the uncommitted state, and executes `ROLLBACK` to restore the original `2000.00` balance.
4. **Part C — Isolation Level Transitions:**
   - Inspects and switches across `READ UNCOMMITTED`, `READ COMMITTED`, `SERIALIZABLE`, and restores `REPEATABLE READ` via `@@transaction_isolation`.
5. **Part D — Two-Session Concurrency Anomalies:**
   - Documents interactive two-terminal steps for observing **Dirty Read** (`READ UNCOMMITTED`) and **Non-Repeatable Read** (`READ COMMITTED`) and verifying how stricter isolation levels eliminate them.

---

## Two-Session Concurrency Anomaly Lab Guide
Because online single-window compilers run statements in one sequential session, execute the steps below across **two separate MySQL terminal/Workbench sessions** connected to the same database:

### 1. Dirty Read (`READ UNCOMMITTED` vs `READ COMMITTED`)
| Step | Session 1 | Session 2 | Observed Effect |
| :--- | :--- | :--- | :--- |
| 1 | `SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;` | `SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;` | Both sessions allow dirty reads |
| 2 | `START TRANSACTION;` <br> `UPDATE Accounts SET balance = balance - 2000 WHERE account_id = 101;` | — | Alice's balance is modified but **uncommitted** |
| 3 | — | `SELECT balance FROM Accounts WHERE account_id = 101;` | Session 2 reads `2000.00` (**Dirty Read**) |
| 4 | `ROLLBACK;` | — | Session 1 cancels the debit |
| 5 | — | `SELECT balance FROM Accounts WHERE account_id = 101;` | Session 2 now reads `4000.00` (inconsistent state) |

> **Prevention:** Repeat with `SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED;` in Session 2. Step 3 returns the committed value (`4000.00`) instead of Session 1's uncommitted write.

### 2. Non-Repeatable Read (`READ COMMITTED` vs `REPEATABLE READ`)
| Step | Session 1 | Session 2 | Observed Effect |
| :--- | :--- | :--- | :--- |
| 1 | — | `SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED;` <br> `START TRANSACTION;` <br> `SELECT balance FROM Accounts WHERE account_id = 102;` | First read returns `4000.00` |
| 2 | `START TRANSACTION;` <br> `UPDATE Accounts SET balance = balance + 500 WHERE account_id = 102;` <br> `COMMIT;` | — | Session 1 commits a new balance (`4500.00`) |
| 3 | — | `SELECT balance FROM Accounts WHERE account_id = 102;` <br> `COMMIT;` | Second read within the same transaction returns `4500.00` (**Non-Repeatable Read**) |

> **Prevention:** Repeat with `REPEATABLE READ` (MySQL's default) in Session 2. Both reads within Session 2's transaction return the same MVCC snapshot value.

---

## Optional Manual Constraint Failure Test
To observe a hard `CHECK` constraint violation (`balance >= 0`) without halting batch execution in online compilers, run this statement individually:
- `UPDATE Accounts SET balance = balance - 10000 WHERE account_id = 101;` $\rightarrow$ Throws `Check constraint 'accounts_chk_1' is violated`.

---

## Online Compiler Usage
1. Open an online MySQL compiler (such as [OneCompiler MySQL](https://onecompiler.com/mysql) or [DB Fiddle](https://www.db-fiddle.com/)).
2. Copy and paste the entire contents of `transactions_and_concurrency.sql` into the editor.
3. Click **Run** to execute the transactions, savepoint recovery, full rollback, and isolation level checks.
