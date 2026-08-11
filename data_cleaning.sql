-- ============================================================
-- Data Cleaning Project
-- Raw tables: customers, orders
-- Goal: profile the raw data, document what's wrong with it,
-- and build clean versions without touching the originals
-- ============================================================

SET SQL_SAFE_UPDATES = 0;

-- ------------------------------------------------------------
-- Step 0: make working copies so the raw tables stay untouched
-- (keeping raw around means I can always show before/after,
-- and if I mess up a fix I don't have to re-import from CSV)
-- ------------------------------------------------------------

CREATE TABLE customer_clean AS
SELECT * FROM customers;

CREATE TABLE order_clean AS
SELECT * FROM orders;

-- give both tables a real row id so duplicate rows can be told apart later
ALTER TABLE customer_clean ADD COLUMN row_id INT AUTO_INCREMENT PRIMARY KEY;


-- ============================================================
-- CUSTOMERS
-- ============================================================

-- ------------------------------------------------------------
-- city / state: whitespace + inconsistent capitalization
-- ------------------------------------------------------------

-- check how many variants exist before touching anything
SELECT city, COUNT(*)
FROM customer_clean
GROUP BY city;

UPDATE customer_clean
SET city = LOWER(TRIM(city));

SELECT state, COUNT(*)
FROM customer_clean
GROUP BY state;

UPDATE customer_clean
SET state = UPPER(TRIM(state));

-- ------------------------------------------------------------
-- name: same whitespace/casing issue
-- ------------------------------------------------------------

UPDATE customer_clean
SET name = TRIM(name);

-- ------------------------------------------------------------
-- signup_channel: whitespace + casing
-- ------------------------------------------------------------

SELECT signup_channel, COUNT(*)
FROM customer_clean
GROUP BY signup_channel;

UPDATE customer_clean
SET signup_channel = LOWER(TRIM(signup_channel));

-- ------------------------------------------------------------
-- signup_date: came in with 3 different date formats mixed
-- together in the same column (DD-MMM-YYYY, YYYY-MM-DD, MM/DD/YYYY)
-- parsing into a real DATE column instead of overwriting the raw one,
-- so I can still show what the source data actually looked like
-- ------------------------------------------------------------

SELECT signup_date, COUNT(*)
FROM customer_clean
GROUP BY signup_date;

ALTER TABLE customer_clean ADD COLUMN clean_signup_date DATE;

UPDATE customer_clean
SET clean_signup_date = CASE
    WHEN signup_date LIKE '__-___-____' THEN STR_TO_DATE(signup_date, '%d-%b-%Y')
    WHEN signup_date LIKE '____-__-__'  THEN STR_TO_DATE(signup_date, '%Y-%m-%d')
    WHEN signup_date LIKE '__/__/____'  THEN STR_TO_DATE(signup_date, '%m/%d/%Y')
END;

--  every row should have parsed, no nulls introduced,
-- and min/max should be a reasonable date range
SELECT COUNT(*) AS total_rows,
       COUNT(clean_signup_date) AS non_null_dates,
       MIN(clean_signup_date) AS earliest,
       MAX(clean_signup_date) AS latest
FROM customer_clean;

-- ------------------------------------------------------------
-- age: -1 shows up as a placeholder for "unknown" instead of
-- an actual null, treating it as missing instead of a real age
-- ------------------------------------------------------------

SELECT COUNT(*) FROM customer_clean WHERE age = -1;

UPDATE customer_clean
SET age = NULL
WHERE age = -1;

-- ------------------------------------------------------------
-- duplicates: some customers got entered twice under the same
-- customer_id with identical info. using email as the match key
-- since it should be unique per person
-- ------------------------------------------------------------

-- preview which emails show up more than once
SELECT email, COUNT(*)
FROM customer_clean
WHERE email != ''
GROUP BY email
HAVING COUNT(*) > 1;

-- preview exactly which rows will get deleted before running the delete
-- (keeping the row with the smaller row_id = the first one entered)
SELECT c1.*
FROM customer_clean c1
JOIN customer_clean c2
    ON c1.customer_id = c2.customer_id
    AND c1.email = c2.email
    AND c1.row_id > c2.row_id;

DELETE c1
FROM customer_clean c1
JOIN customer_clean c2
    ON c1.customer_id = c2.customer_id
    AND c1.email = c2.email
    AND c1.row_id > c2.row_id;

-- confirm no duplicate emails left
SELECT email, COUNT(*)
FROM customer_clean
WHERE email != ''
GROUP BY email
HAVING COUNT(*) > 1;


-- ============================================================
-- ORDERS
-- ============================================================

-- ------------------------------------------------------------
-- status: mixed casing + one actual typo (pendng vs pending),
-- so this needs two separate fixes, not just a LOWER()
-- ------------------------------------------------------------

SELECT status, COUNT(*)
FROM order_clean
GROUP BY status;

UPDATE order_clean
SET status = LOWER(status);

UPDATE order_clean
SET status = 'pending'
WHERE status = 'pendng';

-- ------------------------------------------------------------
-- category / discount_code: same whitespace + casing pattern
-- ------------------------------------------------------------

UPDATE order_clean
SET category = LOWER(TRIM(category));

UPDATE order_clean
SET discount_code = TRIM(discount_code);

-- ------------------------------------------------------------
-- order_date: 4 formats mixed together this time
-- (DD-MMM-YYYY, YYYY-MM-DD, YYYY/MM/DD, MM/DD/YYYY)
-- ------------------------------------------------------------

SELECT order_date, COUNT(*)
FROM order_clean
GROUP BY order_date;

ALTER TABLE order_clean ADD COLUMN clean_date DATE;

UPDATE order_clean
SET clean_date = CASE
    WHEN order_date LIKE '__-___-____' THEN STR_TO_DATE(order_date, '%d-%b-%Y')
    WHEN order_date LIKE '____-__-__'  THEN STR_TO_DATE(order_date, '%Y-%m-%d')
    WHEN order_date LIKE '____/__/__'  THEN STR_TO_DATE(order_date, '%Y/%m/%d')
    WHEN order_date LIKE '__/__/____'  THEN STR_TO_DATE(order_date, '%m/%d/%Y')
END;

-- check for any dates that didn't match one of the 4 known formats
SELECT order_date, COUNT(*)
FROM order_clean
WHERE order_date NOT LIKE '__-___-____'
  AND order_date NOT LIKE '____-__-__'
  AND order_date NOT LIKE '____/__/__'
  AND order_date NOT LIKE '__/__/____'
GROUP BY order_date;

SELECT COUNT(*) AS total_rows,
       COUNT(clean_date) AS non_null_dates,
       MIN(clean_date) AS earliest,
       MAX(clean_date) AS latest
FROM order_clean;

-- ------------------------------------------------------------
-- quantity: stored as text, which caused floating point rounding
-- issues later when doing math on it. casting to a real int
-- ------------------------------------------------------------

SELECT DISTINCT quantity
FROM order_clean
WHERE quantity NOT REGEXP '^-?[0-9]+$';

ALTER TABLE order_clean ADD COLUMN clean_quantity INT;

UPDATE order_clean
SET clean_quantity = CAST(quantity AS SIGNED);

-- ------------------------------------------------------------
-- unit_price: sometimes formatted like a dollar string ($39.99)
-- instead of a plain number
-- ------------------------------------------------------------

ALTER TABLE order_clean ADD COLUMN clean_unit_price DECIMAL(10,2);

UPDATE order_clean
SET clean_unit_price = CAST(REPLACE(REPLACE(unit_price, '$', ''), ',', '') AS DECIMAL(10,2));

-- ------------------------------------------------------------
-- order_total: doesn't always match quantity * unit_price, and
-- is sometimes missing entirely. recalculating it from the
-- cleaned source columns instead of trusting the stored value
-- ------------------------------------------------------------

-- see how many rows actually disagree with the stored total
SELECT order_id, clean_quantity, clean_unit_price, order_total,
       (clean_quantity * clean_unit_price) AS calculated_total
FROM order_clean
WHERE order_total != ''
  AND ABS(CAST(order_total AS DECIMAL(10,2)) - (clean_quantity * clean_unit_price)) > 0.01;

ALTER TABLE order_clean ADD COLUMN clean_order_total DECIMAL(10,2);

UPDATE order_clean
SET clean_order_total = clean_quantity * clean_unit_price
WHERE clean_quantity > 0;

SELECT clean_order_total
FROM order_clean;

-- ------------------------------------------------------------
-- referential integrity: some orders reference a customer_id
-- that doesn't exist in customers at all. can't fix these,
-- so flagging them instead of deleting revenue-bearing rows
-- ------------------------------------------------------------

SELECT o.*
FROM order_clean o
LEFT JOIN customer_clean c ON o.customer_id = c.customer_id
WHERE c.customer_id IS NULL;

ALTER TABLE order_clean ADD COLUMN is_orphan_customer BOOLEAN DEFAULT FALSE;

UPDATE order_clean o
LEFT JOIN customer_clean c ON o.customer_id = c.customer_id
SET o.is_orphan_customer = TRUE
WHERE c.customer_id IS NULL;

SELECT is_orphan_customer
FROM order_clean;

-- ------------------------------------------------------------
-- rows missing product info entirely - nothing to infer this
-- from, so just documenting how many exist for the write-up
-- ------------------------------------------------------------

SELECT COUNT(*)
FROM order_clean
WHERE product_id = '' OR product_id IS NULL;


-- ============================================================
-- DIGGING INTO THE ORPHAN CUSTOMER_IDs
-- 51 orders point at a customer_id that isn't in customer_clean.
-- wanted to know if that's real bad data or something else going on
-- ============================================================

-- pull the actual ids so i can look at them instead of just a count
SELECT DISTINCT o.customer_id
FROM order_clean o
LEFT JOIN customer_clean c ON o.customer_id = c.customer_id
WHERE c.customer_id IS NULL
ORDER BY o.customer_id;

-- most of them are way outside my normal customer_id range, but
-- a handful looked like they could be real ids
SELECT customer_id, LENGTH(customer_id), HEX(customer_id)
FROM customer_clean
WHERE customer_id = 'C0045';

-- came back empty - not a whitespace/hidden char issue, the row is
-- just not in the table at all. checking if customer_clean lost rows
-- the same way orders did on import
SELECT COUNT(*) FROM customer_clean;
SELECT COUNT(*) FROM customers;

-- customers table came in short too (309 instead of 317 raw rows).
-- turned out every missing row had a blank age field - same import
-- bug as orders, just tripping on a different column this time.
-- so some of these "orphans" are real customers that got dropped
-- on import, not bad data from the source file. noted the split
-- in the readme instead of reporting one number.
