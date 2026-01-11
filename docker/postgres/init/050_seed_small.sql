-- Tiny seed dataset for quick local testing.

INSERT INTO countries (code, name, created_at, updated_at)
VALUES
  ('US', 'United States', '2024-01-05 10:00:00', '2024-01-05 10:00:00'),
  ('DE', 'Germany', '2024-01-05 10:00:00', '2024-01-05 10:00:00');

INSERT INTO categories (id, name, created_at, updated_at)
VALUES
  (1, 'Electronics', '2024-01-05 10:00:00', '2024-01-05 10:00:00'),
  (2, 'Books', '2024-01-05 10:00:00', '2024-01-05 10:00:00');

INSERT INTO customers (id, email, name, country_code, created_at, updated_at)
VALUES
  (1, 'alice.smith@example.com', 'Alice Smith', 'US', '2024-01-10 09:00:00', '2024-01-10 09:00:00'),
  (2, 'bob.jones@example.com', 'Bob Jones', 'DE', '2024-01-12 11:00:00', '2024-01-12 11:00:00');

INSERT INTO products (id, name, category_id, price, stock_quantity, is_active, created_at, updated_at)
VALUES
  (1, 'Electronics Gadget 1', 1, 199.99, 25, TRUE, '2024-01-15 12:00:00', '2024-01-15 12:00:00'),
  (2, 'Electronics Cable 2', 1, 29.99, 100, TRUE, '2024-01-15 12:00:00', '2024-01-15 12:00:00'),
  (3, 'Books Paperback 3', 2, 12.50, 200, TRUE, '2024-01-15 12:00:00', '2024-01-15 12:00:00');

INSERT INTO orders (id, customer_id, order_date, status, total_amount, locked, created_at, updated_at)
VALUES
  (1, 1, '2024-03-01 10:30:00', 'completed', 259.97, TRUE, '2024-03-01 10:30:00', '2024-03-01 10:30:00'),
  (2, 2, '2024-03-03 14:20:00', 'pending', 37.50, FALSE, '2024-03-03 14:20:00', '2024-03-03 14:20:00');

INSERT INTO order_items (id, order_id, product_id, quantity, unit_price, created_at, updated_at)
VALUES
  (1, 1, 1, 1, 199.99, '2024-03-01 10:30:00', '2024-03-01 10:30:00'),
  (2, 1, 2, 2, 29.99, '2024-03-01 10:30:00', '2024-03-01 10:30:00'),
  (3, 2, 3, 3, 12.50, '2024-03-03 14:20:00', '2024-03-03 14:20:00');
