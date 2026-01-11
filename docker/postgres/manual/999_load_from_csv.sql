-- Load generated CSV data from /data/generated
-- Wipes existing data first to avoid duplicate key conflicts.

TRUNCATE order_items, orders, products, categories, customers, countries RESTART IDENTITY CASCADE;

COPY countries (code, name, created_at, updated_at)
FROM '/data/generated/countries.csv' WITH (FORMAT csv, HEADER true);

COPY customers (id, email, name, country_code, created_at, updated_at)
FROM '/data/generated/customers.csv' WITH (FORMAT csv, HEADER true);

COPY categories (id, name, created_at, updated_at)
FROM '/data/generated/categories.csv' WITH (FORMAT csv, HEADER true);

COPY products (id, name, category_id, price, stock_quantity, is_active, created_at, updated_at)
FROM '/data/generated/products.csv' WITH (FORMAT csv, HEADER true);

COPY orders (id, customer_id, order_date, status, total_amount, locked, created_at, updated_at)
FROM '/data/generated/orders.csv' WITH (FORMAT csv, HEADER true);

COPY order_items (id, order_id, product_id, quantity, unit_price, created_at, updated_at)
FROM '/data/generated/order_items.csv' WITH (FORMAT csv, HEADER true);
