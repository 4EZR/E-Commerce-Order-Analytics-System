# Automation Design

This document describes how to automate recurring analytics requests, debug a slow query at scale, and integrate with an external BI REST API using the PostgreSQL + Go CLI solution in this repository.

---

## 3.1 Automation Opportunity Identification

### Approach

Each recurring request is treated as a scheduled, idempotent job that:

1. Runs a dedicated SQL/report via the Go CLI.
2. Writes a JSON output artifact to a known location (e.g. `reports/` or object storage).
3. Optionally sends a notification (email/Slack) containing a short summary and a link to the full report.

The idea is “reports as code”: each business request corresponds to a named report in the CLI, making jobs easy to version, monitor, and re-run.

#### Mapping business requests -> reports

- Weekly sales report (every Monday)
  - CLI report: `weekly-sales`
  - Aggregates revenue, orders, AOV by week and category for the previous week.

- Low stock alerts (daily)
  - CLI report: `inventory-alerts`
  - Reuses the logic from Query 5 (inventory turnover) but filters to `Critical` and `Low` stock statuses.

- Customer churn risk (no orders in 60 days)
  - CLI report: `churn-risk`
  - Based on Query 3/6 style logic: customers with last completed order > 60 days ago and RFM “At Risk” or “Lost”.

- Monthly revenue breakdown by category
  - CLI report: `category-revenue-monthly`
  - Reuses Query 2 and Query 4 patterns to aggregate monthly revenue by category.

Each report is implemented as SQL in `sql/answer/*.sql`, loaded at runtime by the CLI (`REPORT_SQL_DIR`), with a thin wrapper in `cmd/reportcli`.

---

### Architecture

High-level flow for an automated report:

```
[Scheduler]  -- cron, CI, or managed scheduler
    |
    v
[Job Runner] -- shell script / CI step / container
    |
    v
[Go CLI: reportcli]
    |
    +--> [Postgres]      -- read-only queries on analytics DB
    |
    +--> [JSON Output]   -- e.g. ./reports/weekly_sales_YYYY-MM-DD.json
    |
    +--> [Notification]  -- optional: Slack / email summary
```

Detailed components:

Scheduler
- Local: cron or systemd timer.
- Hosted: Cloud Scheduler, or Airflow DAG.

Job runner
- Shell script or CI job that:
  - Sets env (PG*, BI_API_URL, BI_API_TOKEN, REPORT_SQL_DIR).
  - Runs `reportcli --report=<name> --output=...`.

Go CLI (reportcli)
- Commands:
  - `--report=<name>` for standard reports.
  - `--push-daily-sales` for the API integration in 3.3.
- Internals:
  - Uses `internal/db` for Postgres connections.
  - Loads SQL from `sql/answer/*.sql` via `internal/reports`.
  - Exports JSON via `internal/export`.

Storage
- For this test: `./reports/*.json` in the repo.
- Real system: S3/GCS with a prefix like `reports/<report_name>/YYYY/MM/DD/`.

Notification (optional)
- Simple: email or Slack webhook with a summary and link.

Technology choices
- Database: PostgreSQL with schema/indexes in `sql/01_schema.sql` and `sql/02_indexes.sql`.
- Processing: Go CLI (single binary) for portability.
- Scheduling: cron, GitHub Actions, or Cloud Scheduler.
- Notifications: SMTP email or Slack webhook.
- BI push: `net/http` client with `Authorization: Bearer <token>`.

---

### Prioritization

1. Low stock alerts (daily)
- Direct impact on operations (preventing stockouts).
- Small output and easy validation.

2. Weekly sales report
- High-visibility business metric.

3. Monthly revenue by category
- Strategic metric, lower urgency.

4. Customer churn risk
- Valuable but more complex to tune and validate.

---

### Scalability (10 concurrent automated reports)

- Process isolation: run each report in its own process/container.
- Concurrency limits: queue or gate at 3-5 parallel jobs to protect Postgres.
- Database: use a read-only replica for analytics load.
- Caching: generate once and reuse within a TTL window for repeated requests.
- Horizontal scaling: multiple runners pulling from a queue (Redis/SQS).

---

## 3.2 Query Performance Debugging

### Problem query

```sql
SELECT
    c.name,
    c.email,
    COUNT(o.id) AS order_count,
    SUM(o.total_amount) AS total_revenue
FROM customers c
LEFT JOIN orders o ON c.id = o.customer_id
WHERE o.order_date >= '2024-01-01'
GROUP BY c.id, c.name, c.email
HAVING COUNT(o.id) > 5
ORDER BY total_revenue DESC;
```

Dataset: ~2M customers, ~15M orders, only PKs (no other indexes).

### Root cause (why it’s slow)
- No supporting index on `orders(order_date)` or `orders(customer_id, order_date)` forces large sequential scans.
- JOIN + GROUP BY across 15M rows is heavy without indexes.
- The WHERE clause turns the LEFT JOIN into an INNER JOIN but still requires scanning many rows to find matches.

### Quick fixes (immediate, minimal change)
- Add indexes:

```sql
CREATE INDEX idx_orders_customer_date
  ON orders(customer_id, order_date);

CREATE INDEX idx_orders_order_date
  ON orders(order_date);
```

- Filter orders first:

```sql
WITH filtered_orders AS (
  SELECT customer_id, total_amount
  FROM orders
  WHERE order_date >= DATE '2024-01-01'
)
SELECT
  c.name,
  c.email,
  COUNT(*) AS order_count,
  SUM(fo.total_amount) AS total_revenue
FROM filtered_orders fo
JOIN customers c ON c.id = fo.customer_id
GROUP BY c.id, c.name, c.email
HAVING COUNT(*) > 5
ORDER BY total_revenue DESC;
```

### Long-term solutions (structural)
- Partition `orders` by date.
- Maintain pre-aggregated customer metrics (nightly rollups).
- Use a reporting replica and tune `work_mem`/parallelism.
- Run ANALYZE regularly for better planner stats.

### Optimized rewrite

```sql
WITH filtered_orders AS (
    SELECT
        customer_id,
        total_amount
    FROM orders
    WHERE order_date >= DATE '2024-01-01'
)
SELECT
    c.name,
    c.email,
    COUNT(*) AS order_count,
    SUM(fo.total_amount) AS total_revenue
FROM filtered_orders fo
JOIN customers c ON c.id = fo.customer_id
GROUP BY c.id, c.name, c.email
HAVING COUNT(*) > 5
ORDER BY total_revenue DESC;
```

---

## 3.3 REST API Integration (Daily Sales)

The goal is to push a daily sales summary to the BI platform via REST:

```json
{
  "report_type": "daily_sales",
  "date": "2024-11-29",
  "data": {
    "total_revenue": 125000.50,
    "total_orders": 450,
    "average_order_value": 277.78,
    "top_category": "Electronics"
  },
  "generated_at": "2024-11-29T08:00:00Z"
}
```

### Approach
- Add a CLI command (`--push-daily-sales`).
- Query Postgres for the given date (default yesterday in UTC).
- Build payload and POST to `https://api.bi-platform.com/v1/reports` with `Authorization: Bearer <token>`.
- Retry on transient errors (3 attempts with backoff).

### Implementation Notes (repo-aligned)
- SQL: `internal/reports/daily_sales.go`.
- API client + retries: `internal/bi/client.go`.
- CLI wiring: `cmd/reportcli/main.go` (`--push-daily-sales`, `--date`, `--api-url`, `--api-token`).

### Scheduling
Cron example (08:00 UTC):

```
0 8 * * * /usr/local/bin/reportcli --push-daily-sales --date=$(date -u +\%F)
```
