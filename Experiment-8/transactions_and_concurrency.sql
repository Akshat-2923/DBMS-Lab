-- Experiment 8: Transaction Management and Concurrency Control
-- Compatible with MySQL 8.0+ (OneCompiler, DB Fiddle, and local MySQL)

DROP TABLE IF EXISTS Accounts;

CREATE TABLE Accounts (
    account_id INT PRIMARY KEY,
    customer_name VARCHAR(50) NOT NULL,
    balance DECIMAL(10,2) NOT NULL CHECK (balance >= 0)
);

INSERT INTO Accounts (account_id, customer_name, balance) VALUES
(101, 'Alice', 5000.00),
(102, 'Bob', 3000.00),
(103, 'Charlie', 2000.00);

SELECT * FROM Accounts ORDER BY account_id;

-- ============================================================================
-- Part A: Banking Transaction with SAVEPOINT, Partial Failure, and COMMIT
-- ============================================================================
START TRANSACTION;

-- Step 1: Deduct 1000.00 from Alice (account 101)
UPDATE Accounts
SET balance = balance - 1000.00
WHERE account_id = 101;

-- Step 2: Mark safe recovery point after successful debit
SAVEPOINT sp_after_debit;

-- Step 3: Simulate partial failure (attempting to credit a non-existent account)
UPDATE Accounts
SET balance = balance + 1000.00
WHERE account_id = 999;

SELECT ROW_COUNT() AS invalid_account_rows_updated;

-- Step 4: Roll back only to the savepoint, preserving Alice's debit step
ROLLBACK TO SAVEPOINT sp_after_debit;

-- Step 5: Credit the valid recipient Bob (account 102) and commit
UPDATE Accounts
SET balance = balance + 1000.00
WHERE account_id = 102;

COMMIT;

-- Expected balances: Alice = 4000.00, Bob = 4000.00, Charlie = 2000.00
SELECT * FROM Accounts ORDER BY account_id;

-- ============================================================================
-- Part B: Full Transaction ROLLBACK (Simulated Aborted Transfer)
-- ============================================================================
BEGIN;

UPDATE Accounts
SET balance = balance - 500.00
WHERE account_id = 103;

-- Temporary uncommitted balance inside the transaction (1500.00)
SELECT account_id, customer_name, balance AS uncommitted_balance
FROM Accounts
WHERE account_id = 103;

-- Simulate transaction failure / cancellation -> full rollback
ROLLBACK;

-- Expected balance restored to 2000.00
SELECT account_id, customer_name, balance AS balance_after_rollback
FROM Accounts
WHERE account_id = 103;

-- ============================================================================
-- Part C: Isolation Levels Inspection & Uncommitted Read Simulation
-- ============================================================================
SELECT @@transaction_isolation AS default_isolation_level;

SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;
SELECT @@transaction_isolation AS current_isolation_level;

START TRANSACTION;
UPDATE Accounts SET balance = balance - 2000.00 WHERE account_id = 101;
SELECT balance AS uncommitted_alice_balance FROM Accounts WHERE account_id = 101;
ROLLBACK;

SELECT balance AS restored_alice_balance FROM Accounts WHERE account_id = 101;

SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED;
SELECT @@transaction_isolation AS current_isolation_level;

SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE;
SELECT @@transaction_isolation AS current_isolation_level;

-- Restore standard MySQL default isolation level
SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;
SELECT @@transaction_isolation AS restored_default_isolation_level;

-- ============================================================================
-- Part D: Two-Session Concurrency Anomaly Walkthrough (Run in 2 Terminals)
-- ============================================================================
-- 1) DIRTY READ (READ UNCOMMITTED) vs PREVENTION (READ COMMITTED)
-- ----------------------------------------------------------------------------
-- [Session 1]
-- SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;
-- START TRANSACTION;
-- UPDATE Accounts SET balance = balance - 2000.00 WHERE account_id = 101;
--
-- [Session 2 - run while Session 1 has NOT committed]
-- SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;
-- SELECT account_id, balance FROM Accounts WHERE account_id = 101; -- Reads 2000.00 (Dirty Read!)
--
-- [Session 1]
-- ROLLBACK;
--
-- [Session 2]
-- SELECT account_id, balance FROM Accounts WHERE account_id = 101; -- Reads 4000.00 (Inconsistent!)
-- -- Repeat with READ COMMITTED in Session 2: Session 2 reads 4000.00 both times (Dirty Read prevented).
--
-- 2) NON-REPEATABLE READ (READ COMMITTED) vs PREVENTION (REPEATABLE READ)
-- ----------------------------------------------------------------------------
-- [Session 2]
-- SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED;
-- START TRANSACTION;
-- SELECT account_id, balance FROM Accounts WHERE account_id = 102; -- First read: 4000.00
--
-- [Session 1]
-- START TRANSACTION;
-- UPDATE Accounts SET balance = balance + 500.00 WHERE account_id = 102;
-- COMMIT;
--
-- [Session 2 - still inside the same transaction]
-- SELECT account_id, balance FROM Accounts WHERE account_id = 102; -- Second read: 4500.00 (Non-Repeatable Read!)
-- COMMIT;
-- -- Repeat with REPEATABLE READ in Session 2: both reads return the snapshot value until COMMIT.
