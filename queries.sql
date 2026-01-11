-- =========================================================
-- queries.sql
-- All six queries with notes on approach, techniques, optimization, assumptions
-- =========================================================

-- Query 1 Notes
-- Approach: Identify first order per customer, bucket to cohort month, then compute cohort revenue and retention.
-- Techniques: CTEs, date_trunc, SUM OVER for running totals, LAG for prior cohort context.
-- Optimization: Filter to 2024 early; aggregate before joins; index orders(customer_id, order_date).
-- Assumptions: order_date reflects acquisition date; revenue stored on orders.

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


-- Query 2 Notes
-- Approach: Aggregate lifetime product sales, compute category totals, then rank within category and compute MoM change.
-- Techniques: CTEs, RANK/PERCENT_RANK, SUM OVER PARTITION, date_trunc for month buckets.
-- Optimization: Aggregate order_items once; join to categories after aggregation.
-- Assumptions: last completed month is current month minus one; uses order_date for revenue timing.

-- Query 2: Product Performance with Ranking and Comparison Create a comprehensive product performance report:
-- For each product, show:
-- Product name, category
-- Total revenue and units sold (all time)
-- Revenue rank within its category (1 = highest revenue)
-- Percentage of category's total revenue this product represents
-- Month-over-month revenue change for the last completed month vs previous month
-- Flag products that are in top 20% of their category by revenue
-- Only include products that had at least one sale
-- Sort by category, then revenue rank


-- Required elements: Window functions (RANK, PERCENT_RANK, SUM OVER PARTITION), CTEs, complex calculations

-- ---------------------------------------------------------
WITH product_sales AS (
    SELECT
        p.id AS product_id,
        p.name AS product_name,
        c.name AS category_name,
        SUM(oi.quantity) AS units_sold,
        SUM(oi.quantity * oi.unit_price) AS total_revenue
    FROM order_items oi
    JOIN orders o ON o.id = oi.order_id
    JOIN products p ON p.id = oi.product_id
    JOIN categories c ON c.id = p.category_id
    GROUP BY p.id, p.name, c.name
),
category_totals AS (
    SELECT
        category_name,
        SUM(total_revenue) AS category_revenue
    FROM product_sales
    GROUP BY category_name
),
month_bounds AS (
    SELECT
        date_trunc('month', CURRENT_DATE) - INTERVAL '1 month' AS last_month_start,
        date_trunc('month', CURRENT_DATE) AS this_month_start,
        date_trunc('month', CURRENT_DATE) - INTERVAL '2 months' AS prev_month_start
),
monthly_sales AS (
    SELECT
        p.id AS product_id,
        date_trunc('month', o.order_date) AS order_month,
        SUM(oi.quantity * oi.unit_price) AS revenue
    FROM order_items oi
    JOIN orders o ON o.id = oi.order_id
    JOIN products p ON p.id = oi.product_id
    GROUP BY p.id, date_trunc('month', o.order_date)
),
last_two_months AS (
    SELECT
        ms.product_id,
        SUM(CASE WHEN ms.order_month = mb.last_month_start THEN ms.revenue ELSE 0 END) AS last_month_revenue,
        SUM(CASE WHEN ms.order_month = mb.prev_month_start THEN ms.revenue ELSE 0 END) AS prev_month_revenue
    FROM monthly_sales ms
    CROSS JOIN month_bounds mb
    WHERE ms.order_month IN (mb.last_month_start, mb.prev_month_start)
    GROUP BY ms.product_id
)
SELECT
    ps.product_name,
    ps.category_name,
    ps.total_revenue,
    ps.units_sold,
    RANK() OVER (PARTITION BY ps.category_name ORDER BY ps.total_revenue DESC) AS category_revenue_rank,
    ROUND(ps.total_revenue / NULLIF(ct.category_revenue, 0) * 100, 2) AS pct_of_category_revenue,
    ROUND((lt.last_month_revenue - lt.prev_month_revenue) / NULLIF(lt.prev_month_revenue, 0) * 100, 2)
        AS mom_revenue_change_pct,
    CASE
        WHEN PERCENT_RANK() OVER (PARTITION BY ps.category_name ORDER BY ps.total_revenue DESC) <= 0.2
            THEN TRUE
        ELSE FALSE
    END AS top_20pct_in_category
FROM product_sales ps
JOIN category_totals ct ON ct.category_name = ps.category_name
LEFT JOIN last_two_months lt ON lt.product_id = ps.product_id
WHERE ps.total_revenue > 0
ORDER BY ps.category_name, category_revenue_rank;

-- ---------------------------------------------------------


-- Query 3 Notes
-- Approach: Compute recency/frequency/monetary per customer, score via CASE/NTILE, then map to segments.
-- Techniques: CTEs, CASE scoring, NTILE for revenue quintiles.
-- Optimization: Filter completed orders in aggregates; avoid repeated scans.
-- Assumptions: Only completed orders count toward RFM; recency based on current_date.

-- Query 3: Customer Segmentation with RFM Analysis Implement RFM (Recency, Frequency, Monetary) analysis to segment customers:
-- Calculate for each customer:
-- Recency: Days since last order
-- Frequency: Total number of completed orders
-- Monetary: Total lifetime revenue
-- RFM Score: Assign scores 1-5 for each dimension (5 = best)
-- Recency: 5 = ordered in last 30 days, 1 = >365 days
-- Frequency: 5 = 20+ orders, 1 = 1-2 orders
-- Monetary: 5 = top 20% revenue, 1 = bottom 20%
-- Segment label based on combined score:
-- "Champions" (RFM >= 12)
-- "Loyal" (RFM 9-11)
-- "At Risk" (RFM 6-8)
-- "Lost" (RFM < 6)
-- Return: customer name, email, recency days, frequency count, monetary value, rfm_score, segment
-- Sort by RFM score descending
-- Required elements: CASE statements, NTILE or complex scoring logic, CTEs for multi-step calculation

----------------------------------------------------------
WITH completed_orders AS (
    SELECT
        o.id,
        o.customer_id,
        o.order_date,
        o.total_amount
    FROM orders o
    WHERE o.status = 'completed'
),
customer_agg AS (
    SELECT
        c.id   AS customer_id,
        c.name AS customer_name,
        c.email,
        DATE_TRUNC('day', CURRENT_DATE) - MAX(DATE_TRUNC('day', co.order_date)) AS recency_interval,
        COUNT(co.id) AS frequency,
        SUM(co.total_amount) AS monetary
    FROM customers c
    JOIN completed_orders co ON co.customer_id = c.id
    GROUP BY c.id, c.name, c.email
    HAVING COUNT(co.id) > 0
),
rfm_base AS (
    SELECT
        customer_id,
        customer_name,
        email,
        EXTRACT(DAY FROM recency_interval)::int AS recency_days,
        frequency,
        monetary
    FROM customer_agg
),
rfm_scored AS (
    SELECT
        rb.*,
        CASE
            WHEN rb.recency_days <= 30  THEN 5
            WHEN rb.recency_days <= 90  THEN 4
            WHEN rb.recency_days <= 180 THEN 3
            WHEN rb.recency_days <= 365 THEN 2
            ELSE 1
        END AS r_score,
        CASE
            WHEN rb.frequency >= 20 THEN 5
            WHEN rb.frequency >= 10 THEN 4
            WHEN rb.frequency >= 5  THEN 3
            WHEN rb.frequency >= 3  THEN 2
            ELSE 1  -- 1-2 orders
        END AS f_score,
        NTILE(5) OVER (ORDER BY rb.monetary) AS m_score_raw
    FROM rfm_base rb
),
rfm_scored_final AS (
    SELECT
        customer_id,
        customer_name,
        email,
        recency_days,
        frequency,
        monetary,
        r_score,
        f_score,
        m_score_raw AS m_score,
        (r_score + f_score + m_score_raw) AS rfm_score
    FROM rfm_scored
),
rfm_segmented AS (
    SELECT
        *,
        CASE
            WHEN rfm_score >= 12 THEN 'Champions'
            WHEN rfm_score BETWEEN 9 AND 11 THEN 'Loyal'
            WHEN rfm_score BETWEEN 6 AND 8 THEN 'At Risk'
            ELSE 'Lost'
        END AS segment
    FROM rfm_scored_final
)
SELECT
    customer_name AS name,
    email,
    recency_days,
    frequency,
    monetary,
    r_score,
    f_score,
    m_score,
    rfm_score,
    segment
FROM rfm_segmented
ORDER BY rfm_score DESC, monetary DESC;


-- Query 4 Notes
-- Approach: Generate a 90-day date series, left join completed orders, then compute 7-day moving averages.
-- Techniques: generate_series, AVG OVER with ROWS BETWEEN, date formatting.
-- Optimization: Restrict orders to last 90 days; use order_date index.
-- Assumptions: Missing days should show zeros; only completed orders are counted.

-- Query 4: Advanced Sales Trend Analysis Create a query that analyzes sales trends and anomalies:
-- For each day in the last 90 days, calculate:
-- Total orders and revenue
-- 7-day moving average of revenue
-- 7-day moving average of order count
-- Percentage difference between today's revenue and the 7-day average
-- Day of week
-- Flag days where revenue is >30% above or below the moving average
-- Only include completed orders
-- Include days with zero orders (should show 0, not be omitted)
-- Required elements: Window functions (AVG OVER with ROWS BETWEEN), date series generation, complex calculations
-- ---------------------------------------------------------

WITH params AS (
    SELECT
        CURRENT_DATE::date AS today,
        (CURRENT_DATE::date - INTERVAL '89 days')::date AS start_date
),
date_series AS (
    SELECT
        generate_series(p.start_date, p.today, INTERVAL '1 day')::date AS dt
    FROM params p
),
daily_agg AS (
    SELECT
        o.order_date::date AS order_date,
        COUNT(o.id) AS orders_count,
        SUM(o.total_amount) AS revenue
    FROM orders o
    WHERE
        o.status = 'completed'
        AND o.order_date::date >= (SELECT start_date FROM params)
        AND o.order_date::date <= (SELECT today FROM params)
    GROUP BY o.order_date::date
),
daily_full AS (
    SELECT
        ds.dt AS day,
        COALESCE(da.orders_count, 0) AS orders_count,
        COALESCE(da.revenue, 0) AS revenue
    FROM date_series ds
    LEFT JOIN daily_agg da
      ON da.order_date = ds.dt
),
daily_with_moving AS (
    SELECT
        day,
        orders_count,
        revenue,

        AVG(revenue) OVER (
            ORDER BY day
            ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
        ) AS revenue_ma_7d,
        AVG(orders_count) OVER (
            ORDER BY day
            ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
        ) AS orders_ma_7d
    FROM daily_full
)
SELECT
    day,
    orders_count,
    revenue,
    revenue_ma_7d,
    orders_ma_7d,
    CASE
        WHEN revenue_ma_7d IS NULL OR revenue_ma_7d = 0 THEN NULL
        ELSE ROUND((revenue - revenue_ma_7d) / revenue_ma_7d * 100, 2)
    END AS revenue_vs_ma_pct,
    TO_CHAR(day, 'Day') AS day_of_week,
    CASE
        WHEN revenue_ma_7d IS NULL OR revenue_ma_7d = 0 THEN 'Normal'
        WHEN (revenue - revenue_ma_7d) / revenue_ma_7d >= 0.3 THEN 'High Anomaly'
        WHEN (revenue - revenue_ma_7d) / revenue_ma_7d <= -0.3 THEN 'Low Anomaly'
        ELSE 'Normal'
    END AS revenue_anomaly_flag
FROM daily_with_moving
ORDER BY day;


-- Query 5 Notes
-- Approach: Aggregate last 90-day sales per product, compute daily rate and stockout estimates.
-- Techniques: CTEs, CASE logic, date math, NULL handling.
-- Optimization: Filter orders by date, aggregate before joins.
-- Assumptions: stock_quantity is current; reorder target is 45 days of stock.

-- Query 5: Inventory Turnover and Stock Analysis Write a complex inventory analysis query:
-- For each product, calculate:
-- Current stock quantity
-- Total units sold in last 90 days
-- Average daily sales rate (units/day)
-- Estimated days until stock out (current stock / daily rate)
-- Last order date
-- Stock status:
-- "Critical" if days until stockout < 7
-- "Low" if days until stockout 7-30
-- "Adequate" if days until stockout 30-90
-- "Overstocked" if days until stockout > 90
-- "Dead Stock" if no sales in 90 days but stock > 0
-- Reorder recommendation (quantity needed to maintain 45 days of stock)
-- Include products with stock > 0 OR products sold in last 90 days
-- Sort by stock status priority, then by days until stockout
-- Required elements: Complex CASE logic, date calculations, mathematical calculations, CTEs

----
WITH params AS (
    SELECT
        CURRENT_DATE::date AS today,
        (CURRENT_DATE::date - INTERVAL '89 days')::date AS start_date
),
sales_90d AS (
    SELECT
        oi.product_id,
        SUM(oi.quantity) AS units_sold_90d,
        MAX(o.order_date::date) AS last_order_date
    FROM order_items oi
    JOIN orders o ON o.id = oi.order_id
    WHERE
        o.status = 'completed'
        AND o.order_date::date >= (SELECT start_date FROM params)
        AND o.order_date::date <= (SELECT today FROM params)
    GROUP BY oi.product_id
),
base AS (
    SELECT
        p.id AS product_id,
        p.name AS product_name,
        p.stock_quantity,
        COALESCE(s.units_sold_90d, 0) AS units_sold_90d,
        s.last_order_date
    FROM products p
    LEFT JOIN sales_90d s ON s.product_id = p.id
    WHERE
        p.stock_quantity > 0
        OR s.product_id IS NOT NULL
),
with_rates AS (
    SELECT
        b.*,
        (b.units_sold_90d::numeric / 90.0) AS avg_daily_sales,
        CASE
            WHEN b.units_sold_90d = 0 THEN NULL
            WHEN b.stock_quantity = 0 THEN 0::numeric
            ELSE b.stock_quantity::numeric / NULLIF((b.units_sold_90d::numeric / 90.0), 0)
        END AS days_until_stockout
    FROM base b
),
with_status AS (
    SELECT
        product_id,
        product_name,
        stock_quantity,
        units_sold_90d,
        avg_daily_sales,
        last_order_date,
        days_until_stockout,
        CASE
            WHEN units_sold_90d = 0 AND stock_quantity > 0 THEN 'Dead Stock'
            WHEN days_until_stockout IS NULL THEN 'Dead Stock'
            WHEN days_until_stockout < 7 THEN 'Critical'
            WHEN days_until_stockout < 30 THEN 'Low'
            WHEN days_until_stockout <= 90 THEN 'Adequate'
            WHEN days_until_stockout > 90 THEN 'Overstocked'
            ELSE 'Adequate'
        END AS stock_status,
        CASE
            WHEN avg_daily_sales <= 0 THEN 0
            ELSE GREATEST(
                CEIL(45 * avg_daily_sales - stock_quantity),
                0
            )::int
        END AS reorder_quantity_45d
    FROM with_rates
)
SELECT
    product_id,
    product_name,
    stock_quantity,
    units_sold_90d,
    avg_daily_sales,
    days_until_stockout,
    last_order_date,
    stock_status,
    reorder_quantity_45d
FROM with_status
ORDER BY
    CASE stock_status
        WHEN 'Critical' THEN 1
        WHEN 'Low'      THEN 2
        WHEN 'Dead Stock' THEN 3
        WHEN 'Adequate' THEN 4
        WHEN 'Overstocked' THEN 5
        ELSE 6
    END,
    days_until_stockout NULLS LAST;


-- Query 6 Notes
-- Approach: Filter 2024 orders, compute inter-order gaps with LAG, aggregate stats, find top category.
-- Techniques: LAG, ROW_NUMBER, STDDEV_SAMP, conditional AVG, window ranking.
-- Optimization: Filter to 2024 first; compute category ranks from aggregated order_items.
-- Assumptions: Trend compares last 3 vs first 3 order values; requires >=3 orders.

-- Query 6: Customer Purchase Pattern Analysis Analyze customer purchase patterns across time:
-- For each customer who ordered in 2024:
-- Customer name and email
-- Total number of orders
-- Average days between orders
-- Standard deviation of days between orders (consistency metric)
-- Most frequently purchased product category
-- Average order value
-- Trend indicator: "Increasing" if last 3 orders' average > first 3 orders' average, else "Decreasing"
-- Customer lifetime (days from first to last order)
-- Only include customers with at least 3 orders
-- Sort by number of orders descending
-- Required elements: Self-joins or window functions with LAG, aggregations, complex date math, string aggregation


WITH orders_2024 AS (
    SELECT
        o.id,
        o.customer_id,
        o.order_date::date AS order_date,
        o.total_amount
    FROM orders o
    WHERE
        o.status = 'completed'
        AND o.order_date >= DATE '2024-01-01'
        AND o.order_date <  DATE '2025-01-01'
),
customer_orders AS (
    SELECT
        customer_id,
        id AS order_id,
        order_date,
        total_amount,
        COUNT(*) OVER (PARTITION BY customer_id) AS order_count_2024
    FROM orders_2024
),
filtered_customers AS (
    SELECT *
    FROM customer_orders
    WHERE order_count_2024 >= 3
),
order_gaps AS (
    SELECT
        customer_id,
        order_id,
        order_date,
        total_amount,
        LAG(order_date) OVER (
            PARTITION BY customer_id
            ORDER BY order_date
        ) AS prev_order_date
    FROM filtered_customers
),
order_gaps_with_diff AS (
    SELECT
        customer_id,
        order_id,
        order_date,
        total_amount,
        prev_order_date,
        CASE
            WHEN prev_order_date IS NULL THEN NULL
            ELSE (order_date - prev_order_date)
        END AS days_since_prev
    FROM order_gaps
),
customer_stats AS (
    SELECT
        c.id   AS customer_id,
        c.name AS customer_name,
        c.email,
        COUNT(og.order_id) AS total_orders_2024,
        AVG(og.days_since_prev) AS avg_days_between_orders,
        STDDEV_POP(og.days_since_prev) AS stddev_days_between_orders,
        (MAX(og.order_date) - MIN(og.order_date))::int AS customer_lifetime_days,
        AVG(og.total_amount) AS avg_order_value
    FROM customers c
    JOIN order_gaps_with_diff og
      ON og.customer_id = c.id
    GROUP BY c.id, c.name, c.email
),
category_pref AS (
    SELECT
        o.customer_id,
        c2.name AS category_name,
        ROW_NUMBER() OVER (
            PARTITION BY o.customer_id
            ORDER BY COUNT(*) DESC
        ) AS rn
    FROM orders_2024 o
    JOIN order_items oi   ON oi.order_id = o.id
    JOIN products p       ON p.id = oi.product_id
    JOIN categories c2    ON c2.id = p.category_id
    GROUP BY o.customer_id, c2.name
),
category_pref_top AS (
    SELECT
        customer_id,
        category_name AS most_frequent_category
    FROM category_pref
    WHERE rn = 1
),
order_ranked AS (

    SELECT
        customer_id,
        order_id,
        order_date,
        total_amount,
        ROW_NUMBER() OVER (
            PARTITION BY customer_id
            ORDER BY order_date ASC
        ) AS rn_asc,
        ROW_NUMBER() OVER (
            PARTITION BY customer_id
            ORDER BY order_date DESC
        ) AS rn_desc
    FROM filtered_customers
),
order_trend AS (
    SELECT
        customer_id,
        AVG(CASE WHEN rn_asc <= 3 THEN total_amount END) AS first3_avg,
        AVG(CASE WHEN rn_desc <= 3 THEN total_amount END) AS last3_avg
    FROM order_ranked
    GROUP BY customer_id
),
trend_labeled AS (
    SELECT
        customer_id,
        first3_avg,
        last3_avg,
        CASE
            WHEN first3_avg IS NULL OR last3_avg IS NULL THEN 'Decreasing'
            WHEN last3_avg > first3_avg THEN 'Increasing'
            ELSE 'Decreasing'
        END AS trend_indicator
    FROM order_trend
)
SELECT
    cs.customer_name AS name,
    cs.email,
    cs.total_orders_2024       AS total_orders,
    cs.avg_days_between_orders,
    cs.stddev_days_between_orders,
    cpt.most_frequent_category,
    cs.avg_order_value,
    tl.trend_indicator,
    cs.customer_lifetime_days  AS customer_lifetime_days
FROM customer_stats cs
LEFT JOIN category_pref_top cpt
       ON cpt.customer_id = cs.customer_id
LEFT JOIN trend_labeled tl
       ON tl.customer_id = cs.customer_id
ORDER BY
    cs.total_orders_2024 DESC,
    cs.avg_order_value DESC;
