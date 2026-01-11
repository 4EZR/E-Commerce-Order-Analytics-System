// Package reports defines the daily sales SQL used for BI push.
package reports

const dailySalesSQL = `WITH day_orders AS (
    SELECT
        o.id,
        o.total_amount
    FROM orders o
    WHERE o.status = 'completed'
      AND o.order_date >= $1
      AND o.order_date < $1 + INTERVAL '1 day'
),
category_revenue AS (
    SELECT
        c.name AS category_name,
        SUM(oi.quantity * oi.unit_price) AS revenue
    FROM orders o
    JOIN order_items oi ON oi.order_id = o.id
    JOIN products p ON p.id = oi.product_id
    JOIN categories c ON c.id = p.category_id
    WHERE o.status = 'completed'
      AND o.order_date >= $1
      AND o.order_date < $1 + INTERVAL '1 day'
    GROUP BY c.name
),
category_top AS (
    SELECT category_name
    FROM category_revenue
    ORDER BY revenue DESC
    LIMIT 1
)
SELECT
    COALESCE(SUM(d.total_amount), 0) AS total_revenue,
    COUNT(d.id) AS total_orders,
    CASE WHEN COUNT(d.id) = 0 THEN 0
         ELSE ROUND(SUM(d.total_amount) / COUNT(d.id), 2)
    END AS average_order_value,
    COALESCE((SELECT category_name FROM category_top), '') AS top_category
FROM day_orders d;`

// DailySalesSQL returns the BI daily sales summary query.
func DailySalesSQL() string {
	return dailySalesSQL
}
