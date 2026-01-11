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
