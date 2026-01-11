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
