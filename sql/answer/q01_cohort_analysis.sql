-- Query 1: Customer Cohort Analysis with Running Totals Write a query that shows monthly customer acquisition and retention metrics:
-- Group customers by the month they first ordered (cohort month)
-- For each cohort month, show:
-- Number of new customers acquired
-- Total revenue from that cohort in their first month
-- Running total of all customers acquired up to that month
-- Percentage of customers from that cohort who ordered again in the following month (retention rate)
-- Only include data from 2024
-- Sort by cohort month
-- Required elements: Window functions (SUM OVER, LAG/LEAD), CTEs, date functions

-- ---------------------------------------------------------
WITH first_orders AS (
    SELECT
        customer_id,
        MIN(order_date) AS first_order_date
    FROM orders
    GROUP BY customer_id
),
cohorts AS (
    SELECT
        customer_id,
        date_trunc('month', first_order_date)::date AS cohort_month
    FROM first_orders
    WHERE first_order_date >= DATE '2024-01-01'
      AND first_order_date < DATE '2025-01-01'
),
orders_2024 AS (
    SELECT
        id,
        customer_id,
        order_date,
        total_amount,
        date_trunc('month', order_date)::date AS order_month
    FROM orders
    WHERE order_date >= DATE '2024-01-01'
      AND order_date < DATE '2025-01-01'
),
cohort_new AS (
    SELECT
        cohort_month,
        COUNT(*) AS new_customers
    FROM cohorts
    GROUP BY cohort_month
),
cohort_revenue AS (
    SELECT
        c.cohort_month,
        COALESCE(SUM(o.total_amount), 0) AS first_month_revenue
    FROM cohorts c
    LEFT JOIN orders_2024 o
        ON o.customer_id = c.customer_id
       AND o.order_month = c.cohort_month
    GROUP BY c.cohort_month
),
cohort_retention AS (
    SELECT
        c.cohort_month,
        COUNT(DISTINCT o.customer_id) AS retained_customers
    FROM cohorts c
    JOIN orders_2024 o
        ON o.customer_id = c.customer_id
       AND o.order_month = (c.cohort_month + INTERVAL '1 month')::date
    GROUP BY c.cohort_month
),
cohort_metrics AS (
    SELECT
        n.cohort_month,
        n.new_customers,
        r.first_month_revenue,
        COALESCE(rt.retained_customers, 0) AS retained_customers
    FROM cohort_new n
    JOIN cohort_revenue r
        ON r.cohort_month = n.cohort_month
    LEFT JOIN cohort_retention rt
        ON rt.cohort_month = n.cohort_month
)
SELECT
    cohort_month,
    new_customers,
    first_month_revenue,
    SUM(new_customers) OVER (ORDER BY cohort_month) AS running_customers,
    CASE
        WHEN new_customers = 0 THEN 0
        ELSE ROUND(retained_customers::numeric / new_customers * 100, 2)
    END AS next_month_retention_rate,
    LAG(new_customers) OVER (ORDER BY cohort_month) AS prev_cohort_new_customers
FROM cohort_metrics
ORDER BY cohort_month;

-- ---------------------------------------------------------
