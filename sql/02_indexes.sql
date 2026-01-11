
-- 02_indexes.sql - Performance indexes for analytics


CREATE INDEX IF NOT EXISTS idx_customers_country_code
    ON customers(country_code);

CREATE INDEX IF NOT EXISTS idx_products_category_id
    ON products(category_id);
CREATE INDEX IF NOT EXISTS idx_products_name
    ON products(name);

CREATE INDEX IF NOT EXISTS idx_orders_customer_date
    ON orders(customer_id, order_date);

CREATE INDEX IF NOT EXISTS idx_orders_status_date
    ON orders(status, order_date);

CREATE INDEX IF NOT EXISTS idx_orders_order_date
    ON orders(order_date);

CREATE INDEX IF NOT EXISTS idx_order_items_order_id
    ON order_items(order_id);

CREATE INDEX IF NOT EXISTS idx_order_items_product_id
    ON order_items(product_id);
