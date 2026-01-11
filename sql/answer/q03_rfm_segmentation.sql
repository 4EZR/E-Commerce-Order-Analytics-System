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
