Schema (Simplified)

```sql
-- Customers table
CREATE TABLE customers (
    id SERIAL PRIMARY KEY,
    email VARCHAR(255) UNIQUE NOT NULL,
    name VARCHAR(255) NOT NULL,
    country VARCHAR(100),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Products table
CREATE TABLE products (
    id SERIAL PRIMARY KEY,
    name VARCHAR(255) NOT NULL,
    category VARCHAR(100),
    price DECIMAL(10,2) NOT NULL,
    stock_quantity INT DEFAULT 0
);

-- Orders table
CREATE TABLE orders (
    id SERIAL PRIMARY KEY,
    customer_id INT REFERENCES customers(id),
    order_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    status VARCHAR(50), -- 'pending', 'completed', 'cancelled'
    total_amount DECIMAL(10,2)
);

-- Order items table
CREATE TABLE order_items (
    id SERIAL PRIMARY KEY,
    order_id INT REFERENCES orders(id),
    product_id INT REFERENCES products(id),
    quantity INT NOT NULL,
    unit_price DECIMAL(10,2) NOT NULL
);
```

Schema (Implemented, Improved)
- Enum `order_status` guarantees valid states without free-text drift.
- Normalized `categories` and `countries` with FK constraints for integrity.
- BIGSERIAL IDs on high-volume tables (`customers`, `orders`, `order_items`) to avoid overflow.
- CHECK constraints enforce non-negative price/quantity/total.
- `order_items` uses UNIQUE(order_id, product_id) to prevent duplicate lines.

```sql
CREATE TYPE order_status AS ENUM ('pending', 'completed', 'cancelled');

CREATE TABLE countries (
    code        CHAR(2) PRIMARY KEY,
    name        VARCHAR(100) NOT NULL,
    created_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE customers (
    id          BIGSERIAL PRIMARY KEY,
    email       VARCHAR(255) NOT NULL UNIQUE,
    name        VARCHAR(255) NOT NULL,
    country_code CHAR(2) NOT NULL REFERENCES countries(code),
    created_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE categories (
    id          SERIAL PRIMARY KEY,
    name        VARCHAR(100) NOT NULL UNIQUE,
    created_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE products (
    id             BIGSERIAL PRIMARY KEY,
    name           VARCHAR(255) NOT NULL,
    category_id    INT REFERENCES categories(id),
    price          NUMERIC(10,2) NOT NULL CHECK (price >= 0),
    stock_quantity INT NOT NULL DEFAULT 0 CHECK (stock_quantity >= 0),
    is_active      BOOLEAN NOT NULL DEFAULT TRUE,
    created_at     TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at     TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE orders (
    id           BIGSERIAL PRIMARY KEY,
    customer_id  BIGINT NOT NULL REFERENCES customers(id),
    order_date   TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    status       order_status NOT NULL DEFAULT 'pending',
    total_amount NUMERIC(10,2) NOT NULL DEFAULT 0.00 CHECK (total_amount >= 0),
    locked       BOOLEAN NOT NULL DEFAULT FALSE,
    created_at   TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at   TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE order_items (
    id          BIGSERIAL PRIMARY KEY,
    order_id    BIGINT NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
    product_id  BIGINT NOT NULL REFERENCES products(id),
    quantity    INT NOT NULL CHECK (quantity > 0),
    unit_price  NUMERIC(10,2) NOT NULL CHECK (unit_price >= 0),
    created_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

ALTER TABLE order_items
    ADD CONSTRAINT uq_order_items_order_product UNIQUE (order_id, product_id);
```
Mermaid Diagram
- https://www.mermaidchart.com/app/projects/db36752e-5657-4b54-8533-eef435dae017/diagrams/10495dca-1c86-4e8a-a156-dd45402bf561/share/invite/eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJkb2N1bWVudElEIjoiMTA0OTVkY2EtMWM4Ni00ZThhLWExNTYtZGQ0NTQwMmJmNTYxIiwiYWNjZXNzIjoiVmlldyIsImlhdCI6MTc2ODEyMzQxMH0.aQ77SPtt6hB1A97oJvMXv4dJRnWQ3Uv8BLlLVpLejxY


Performance Issues (1M+ customers, 10M+ orders, 50M+ order_items)
- Large scans on orders by date/status without selective indexes
- Heavy joins orders -> order_items -> products for analytics will be costly
- Aggregations by customer or country will require full scans without supporting indexes
- Write amplification from large order_items inserts can slow queries if indexes are missing or poorly chosen
- Storing total_amount requires consistent updates or recalculation for accuracy at scale

Index Recommendations (8) (see `sql/02_indexes.sql`)
- customers(country_code): speeds country-based segmentation and rollups
- products(category_id): speeds category rollups and filters
- products(name): supports product name search and lookups
- orders(customer_id, order_date): speeds customer history and cohort queries
- orders(status, order_date): speeds status dashboards over time
- orders(order_date): supports time-range filters and trend scans
- order_items(order_id): speeds order detail lookups and joins
- order_items(product_id): speeds product performance joins

Schema Improvements (More Detail)
- Enforce reference data: `countries` master table + FK for consistent ISO codes.
- Normalize categories: avoids free-text category drift and enables category analytics.
- BIGSERIAL for high-volume tables to avoid integer overflow.
- Add CHECK constraints for price/quantity/total to prevent invalid rows.
- Consider partitioning `orders` and `order_items` by date once data is very large.

Go Report CLI
- Build: `go run ./cmd/reportcli --report=cohort-analysis`
- Reports: `cohort-analysis`, `product-performance`, `rfm-segmentation`
- Date range (cohort): `--start-date=2024-01-01 --end-date=2025-01-01`
- Config file: `--config=config.example.json`
- Output directory: `--output=./reports`
- SQL source: report queries are loaded from `sql/answer/*.sql` (set `REPORT_SQL_DIR` if needed)
- Daily sales push: `go run ./cmd/reportcli --push-daily-sales --date=2024-11-29`
- Cron example: `0 8 * * * /usr/local/bin/go run ./cmd/reportcli --push-daily-sales --date=$(date -u +\%F)`

Example Usage
- Basic usage: `go run ./cmd/reportcli --report=product-performance --output=reports/`
- With date range: `go run ./cmd/reportcli --report=cohort-analysis --start-date=2024-01-01 --end-date=2025-01-01`
- With config file: `go run ./cmd/reportcli --config=config.example.json --report=rfm-segmentation`
- Dry run (show SQL): `go run ./cmd/reportcli --report=product-performance --dry-run`

Logging
- The CLI logs query duration, rows returned, output path, and errors to stdout (see `cmd/reportcli/main.go`).

Docker (Go CLI + Python)
- Build image: `docker build -t archipelago-tools .`
- Run Go report (local DB): `docker run --rm --env-file .env -v "$PWD/reports:/app/reports" archipelago-tools --report=product-performance`
- Run Go report (compose network): `docker run --rm --network archipelago_default -e PGHOST=postgres -e PGPORT=5432 -e PGUSER=screening -e PGPASSWORD=screening -e PGDATABASE=screening_ecom -v "$PWD/reports:/app/reports" archipelago-tools --report=product-performance`
- Run Python generator: `docker run --rm -v "$PWD/data:/app/data" archipelago-tools python /app/scripts/python/generate_dummy.py --mode=small --output-dir=/app/data/generated`

