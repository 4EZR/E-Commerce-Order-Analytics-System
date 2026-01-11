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
