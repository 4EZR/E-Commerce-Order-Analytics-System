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
