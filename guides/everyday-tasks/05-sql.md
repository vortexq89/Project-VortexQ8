# SQL: everyday tasks

Short answers to the things people do most often in SQL: selecting, filtering, sorting, joining, grouping and changing rows. The examples use standard SQL that works in SQLite, PostgreSQL, MySQL and SQL Server, and say so where the systems differ.

## Create a table and insert rows in SQL

```sql
CREATE TABLE customers (
    id      INTEGER PRIMARY KEY,
    name    TEXT NOT NULL,
    city    TEXT,
    joined  DATE
);

CREATE TABLE orders (
    id          INTEGER PRIMARY KEY,
    customer_id INTEGER NOT NULL REFERENCES customers(id),
    amount      DECIMAL(10, 2) NOT NULL,
    created     DATE
);

INSERT INTO customers (id, name, city, joined) VALUES
    (1, 'Ann', 'Oslo', '2023-01-15'),
    (2, 'Bob', 'Paris', '2023-06-01'),
    (3, 'Cid', 'Oslo', '2024-02-20');

INSERT INTO orders (id, customer_id, amount, created) VALUES
    (1, 1, 50.00, '2024-03-01'),
    (2, 1, 20.00, '2024-03-05'),
    (3, 2, 75.50, '2024-03-07');
```

For a key that counts up by itself use `INTEGER PRIMARY KEY` in SQLite, `GENERATED ALWAYS AS IDENTITY` in PostgreSQL, `AUTO_INCREMENT` in MySQL and `IDENTITY(1,1)` in SQL Server.

## Select, filter and sort rows in SQL

```sql
SELECT name, city FROM customers;

SELECT * FROM customers WHERE city = 'Oslo' AND joined >= '2024-01-01';

SELECT * FROM customers WHERE city IN ('Oslo', 'Paris') AND name LIKE 'A%';

SELECT * FROM orders WHERE amount BETWEEN 20 AND 60;

SELECT * FROM customers WHERE city IS NULL;        -- never "= NULL"

SELECT * FROM orders ORDER BY amount DESC, created ASC;

SELECT DISTINCT city FROM customers;
```

## Reverse the order of results in SQL

A table has no order of its own, so "reverse" means sorting the other way with `DESC`.

```sql
SELECT * FROM orders ORDER BY created DESC;
SELECT * FROM orders ORDER BY id DESC;
```

## Limit the number of rows and page through results in SQL

```sql
SELECT * FROM orders ORDER BY amount DESC LIMIT 10;             -- SQLite, PostgreSQL, MySQL
SELECT * FROM orders ORDER BY amount DESC LIMIT 10 OFFSET 20;   -- rows 21 to 30
```

SQL Server writes `SELECT TOP 10 * FROM orders ORDER BY amount DESC`, or for pages `ORDER BY amount DESC OFFSET 20 ROWS FETCH NEXT 10 ROWS ONLY`.

## Join two tables in SQL

`INNER JOIN` keeps rows that have a match on both sides. `LEFT JOIN` keeps every row of the left table and fills the right side with NULL where nothing matches.

```sql
SELECT c.name, o.amount, o.created
FROM customers AS c
INNER JOIN orders AS o ON o.customer_id = c.id;

SELECT c.name, o.amount
FROM customers AS c
LEFT JOIN orders AS o ON o.customer_id = c.id;

-- customers without any order
SELECT c.name
FROM customers AS c
LEFT JOIN orders AS o ON o.customer_id = c.id
WHERE o.id IS NULL;
```

## Count, sum and group rows in SQL

`WHERE` filters rows before grouping, `HAVING` filters the groups.

```sql
SELECT COUNT(*) FROM orders;

SELECT COUNT(*) AS orders, SUM(amount) AS total, AVG(amount) AS average,
       MIN(amount) AS smallest, MAX(amount) AS largest
FROM orders;

SELECT c.name, COUNT(o.id) AS orders, COALESCE(SUM(o.amount), 0) AS total
FROM customers AS c
LEFT JOIN orders AS o ON o.customer_id = c.id
GROUP BY c.id, c.name
HAVING COUNT(o.id) >= 1
ORDER BY total DESC;
```

## Update and delete rows in SQL

Always write the `WHERE` first: without it every row is changed. Try the condition with a `SELECT` before you run the change.

```sql
UPDATE customers SET city = 'Bergen' WHERE id = 3;

UPDATE orders SET amount = amount * 1.10 WHERE created < '2024-03-06';

DELETE FROM orders WHERE id = 2;
```

## Use a transaction in SQL

Changes inside a transaction happen together or not at all.

```sql
BEGIN;
UPDATE orders SET amount = amount - 10 WHERE id = 1;
UPDATE orders SET amount = amount + 10 WHERE id = 3;
COMMIT;      -- or ROLLBACK; to undo everything since BEGIN
```

SQL Server writes `BEGIN TRANSACTION`, MySQL also accepts `START TRANSACTION`.

## Find duplicate rows in SQL

```sql
SELECT city, COUNT(*) AS how_many
FROM customers
GROUP BY city
HAVING COUNT(*) > 1;
```

## Use a subquery and a common table expression in SQL

```sql
SELECT name FROM customers
WHERE id IN (SELECT customer_id FROM orders WHERE amount > 60);

SELECT * FROM orders WHERE amount > (SELECT AVG(amount) FROM orders);

WITH totals AS (
    SELECT customer_id, SUM(amount) AS total
    FROM orders
    GROUP BY customer_id
)
SELECT c.name, t.total
FROM totals AS t
JOIN customers AS c ON c.id = t.customer_id
WHERE t.total > 60;
```

## Get the top row of each group in SQL

A window function numbers the rows inside each group.

```sql
SELECT customer_id, amount, created
FROM (
    SELECT o.*, ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY amount DESC) AS rn
    FROM orders AS o
) AS ranked
WHERE rn = 1;

SELECT id, amount, SUM(amount) OVER (ORDER BY created, id) AS running_total
FROM orders;
```

## Use CASE and handle NULL in SQL

```sql
SELECT id, amount,
       CASE WHEN amount >= 60 THEN 'large'
            WHEN amount >= 30 THEN 'medium'
            ELSE 'small' END AS size
FROM orders;

SELECT name, COALESCE(city, 'unknown') AS city FROM customers;
```

## Change a table and add an index in SQL

```sql
ALTER TABLE customers ADD COLUMN email TEXT;

CREATE INDEX idx_orders_customer ON orders (customer_id);
CREATE UNIQUE INDEX idx_customers_email ON customers (email);

DROP INDEX idx_orders_customer;
DROP TABLE orders;
```

An index makes searches on its columns fast and makes inserts a little slower. SQL Server writes `ALTER TABLE customers ADD email NVARCHAR(200)` without the word COLUMN, and `DROP INDEX idx_orders_customer ON orders`.

## Work with text and dates in SQL

```sql
SELECT UPPER(name), LOWER(name), LENGTH(name), TRIM(name) FROM customers;
SELECT name || ' from ' || city FROM customers;         -- SQLite, PostgreSQL
SELECT CONCAT(name, ' from ', city) FROM customers;     -- MySQL, SQL Server, PostgreSQL
SELECT * FROM orders WHERE created >= '2024-03-01' AND created < '2024-04-01';
```

The current date is `CURRENT_DATE` (SQLite, PostgreSQL, MySQL) or `CAST(GETDATE() AS DATE)` (SQL Server). SQL Server uses `LEN(name)` instead of `LENGTH(name)`.

## Avoid SQL injection with parameters

Never build a query by putting user input into the SQL text. Pass values as parameters, and the database treats them as data only.

```python
import sqlite3

connection = sqlite3.connect("shop.db")
name = "Ann'; DROP TABLE customers; --"
rows = connection.execute("SELECT id, name FROM customers WHERE name = ?", (name,)).fetchall()
```

Other drivers use `%s` (psycopg, MySQL connectors), `@name` (SQL Server, C#) or `$1` (PostgreSQL in Node.js) as the placeholder.
