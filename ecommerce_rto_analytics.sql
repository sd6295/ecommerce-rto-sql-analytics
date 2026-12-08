-- ============================================================================
-- Project: E-Commerce Order & Return-to-Origin (RTO) Risk Analytics
-- Dialect: PostgreSQL / ANSI SQL
-- Description: Relational schema, indexing, sample seed data, and analytical
--              queries to identify COD RTO patterns, high-risk pincodes, and
--              repeat-returner behaviour.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. SCHEMA CREATION (Normalized 3NF Design)
-- ----------------------------------------------------------------------------

DROP TABLE IF EXISTS order_items CASCADE;
DROP TABLE IF EXISTS orders CASCADE;
DROP TABLE IF EXISTS products CASCADE;
DROP TABLE IF EXISTS customers CASCADE;

CREATE TABLE customers (
    customer_id     SERIAL PRIMARY KEY,
    full_name       VARCHAR(100) NOT NULL,
    email           VARCHAR(120) UNIQUE NOT NULL,
    city            VARCHAR(60)  NOT NULL,
    state           VARCHAR(60)  NOT NULL,
    pincode         VARCHAR(10)  NOT NULL,
    account_created DATE         NOT NULL
);

CREATE TABLE products (
    product_id      SERIAL PRIMARY KEY,
    product_name    VARCHAR(120)   NOT NULL,
    category        VARCHAR(60)    NOT NULL,
    unit_price      NUMERIC(10, 2) NOT NULL CHECK (unit_price >= 0)
);

CREATE TABLE orders (
    order_id        SERIAL PRIMARY KEY,
    customer_id     INT            NOT NULL REFERENCES customers(customer_id),
    order_timestamp TIMESTAMP      NOT NULL,
    payment_mode    VARCHAR(20)    NOT NULL CHECK (payment_mode IN ('COD', 'UPI', 'CARD', 'NETBANKING')),
    order_status    VARCHAR(20)    NOT NULL CHECK (order_status IN ('DELIVERED', 'RTO', 'CANCELLED', 'IN_TRANSIT')),
    shipping_city   VARCHAR(60)    NOT NULL,
    shipping_pincode VARCHAR(10)   NOT NULL,
    discount_amount NUMERIC(10, 2) DEFAULT 0.00
);

CREATE TABLE order_items (
    order_item_id   SERIAL PRIMARY KEY,
    order_id        INT            NOT NULL REFERENCES orders(order_id) ON DELETE CASCADE,
    product_id      INT            NOT NULL REFERENCES products(product_id),
    quantity        INT            NOT NULL CHECK (quantity > 0),
    item_price      NUMERIC(10, 2) NOT NULL CHECK (item_price >= 0)
);

-- Performance indexes for frequent join and filter columns
CREATE INDEX idx_orders_customer_id ON orders(customer_id);
CREATE INDEX idx_orders_status_payment ON orders(order_status, payment_mode);
CREATE INDEX idx_orders_pincode ON orders(shipping_pincode);
CREATE INDEX idx_order_items_order_id ON order_items(order_id);


-- ----------------------------------------------------------------------------
-- 2. SEED DATA
-- ----------------------------------------------------------------------------

INSERT INTO customers (full_name, email, city, state, pincode, account_created) VALUES
('Aarav Sharma',   'aarav.s@example.com',   'Kolkata',   'West Bengal', '700001', '2025-01-12'),
('Priya Nair',     'priya.n@example.com',   'Bengaluru', 'Karnataka',   '560034', '2025-02-05'),
('Rohan Verma',    'rohan.v@example.com',   'Lucknow',   'Uttar Pradesh','226010','2025-03-18'),
('Sneha Das',      'sneha.d@example.com',   'Howrah',    'West Bengal', '711204', '2025-04-02'),
('Vikram Singh',   'vikram.s@example.com',  'Jaipur',    'Rajasthan',   '302017', '2025-04-20'),
('Ananya Gupta',   'ananya.g@example.com',  'Mumbai',    'Maharashtra', '400053', '2025-05-11');

INSERT INTO products (product_name, category, unit_price) VALUES
('Wireless ANC Headphones', 'Electronics', 3499.00),
('Running Sneakers Pro',    'Footwear',    2799.00),
('Cotton Oversized Hoodie', 'Apparel',     1499.00),
('Smart Fitness Band',      'Electronics', 2199.00),
('Stainless Steel Flask',   'Home',         699.00);

INSERT INTO orders (customer_id, order_timestamp, payment_mode, order_status, shipping_city, shipping_pincode, discount_amount) VALUES
(1, '2026-01-05 11:20:00', 'UPI',  'DELIVERED', 'Kolkata',   '700001', 200.00),
(1, '2026-02-14 19:45:00', 'COD',  'DELIVERED', 'Kolkata',   '700001',   0.00),
(2, '2026-01-18 14:10:00', 'CARD', 'DELIVERED', 'Bengaluru', '560034', 300.00),
(3, '2026-01-22 23:15:00', 'COD',  'RTO',       'Lucknow',   '226010',   0.00),
(3, '2026-02-03 01:40:00', 'COD',  'RTO',       'Lucknow',   '226010', 150.00),
(3, '2026-02-25 16:05:00', 'COD',  'DELIVERED', 'Lucknow',   '226010',   0.00),
(4, '2026-02-10 10:30:00', 'UPI',  'DELIVERED', 'Howrah',    '711204', 100.00),
(5, '2026-02-12 22:50:00', 'COD',  'RTO',       'Jaipur',    '302017',   0.00),
(5, '2026-03-01 23:30:00', 'COD',  'RTO',       'Jaipur',    '302017', 200.00),
(6, '2026-03-04 15:12:00', 'UPI',  'DELIVERED', 'Mumbai',    '400053',   0.00);

INSERT INTO order_items (order_id, product_id, quantity, item_price) VALUES
(1, 1, 1, 3499.00),
(2, 5, 2,  699.00),
(3, 2, 1, 2799.00),
(4, 1, 1, 3499.00),
(5, 4, 2, 2199.00),
(6, 3, 1, 1499.00),
(7, 3, 2, 1499.00),
(8, 2, 1, 2799.00),
(9, 1, 1, 3499.00),
(10, 4, 1, 2199.00);


-- ----------------------------------------------------------------------------
-- 3. ANALYTICAL QUERIES
-- ----------------------------------------------------------------------------

-- Query 1: RTO Rate & Revenue Loss Breakdown by Payment Mode (Aggregations + CASE)
SELECT
    o.payment_mode,
    COUNT(DISTINCT o.order_id) AS total_orders,
    COUNT(DISTINCT CASE WHEN o.order_status = 'RTO' THEN o.order_id END) AS rto_orders,
    ROUND(
        100.0 * COUNT(DISTINCT CASE WHEN o.order_status = 'RTO' THEN o.order_id END)
        / NULLIF(COUNT(DISTINCT o.order_id), 0), 2
    ) AS rto_rate_pct,
    SUM(CASE WHEN o.order_status = 'RTO' THEN (oi.quantity * oi.item_price) - o.discount_amount ELSE 0 END) AS blocked_rto_gmv
FROM orders o
JOIN order_items oi ON o.order_id = oi.order_id
WHERE o.order_status IN ('DELIVERED', 'RTO')
GROUP BY o.payment_mode
ORDER BY rto_rate_pct DESC;


-- Query 2: High-Risk Pincode Ranking using CTE and Window Functions (DENSE_RANK)
WITH pincode_metrics AS (
    SELECT
        shipping_pincode,
        shipping_city,
        COUNT(*) AS dispatched_orders,
        SUM(CASE WHEN order_status = 'RTO' THEN 1 ELSE 0 END) AS rto_count,
        ROUND(
            100.0 * SUM(CASE WHEN order_status = 'RTO' THEN 1 ELSE 0 END) / COUNT(*),
            2
        ) AS rto_percentage
    FROM orders
    WHERE order_status IN ('DELIVERED', 'RTO')
    GROUP BY shipping_pincode, shipping_city
)
SELECT
    shipping_pincode,
    shipping_city,
    dispatched_orders,
    rto_count,
    rto_percentage,
    DENSE_RANK() OVER (ORDER BY rto_percentage DESC, rto_count DESC) AS risk_rank
FROM pincode_metrics
ORDER BY risk_rank, dispatched_orders DESC;


-- Query 3: Customer-Level Sequential Order History & Previous Order Outcome (LAG)
SELECT
    c.customer_id,
    c.full_name,
    o.order_id,
    o.order_timestamp,
    o.payment_mode,
    o.order_status,
    LAG(o.order_status) OVER (
        PARTITION BY c.customer_id
        ORDER BY o.order_timestamp
    ) AS previous_order_status,
    ROW_NUMBER() OVER (
        PARTITION BY c.customer_id
        ORDER BY o.order_timestamp
    ) AS customer_order_seq
FROM customers c
JOIN orders o ON c.customer_id = o.customer_id
ORDER BY c.customer_id, o.order_timestamp;


-- Query 4: Identify Repeat RTO Offenders (Consecutive RTOs using CTE + LAG)
WITH ordered_events AS (
    SELECT
        customer_id,
        order_id,
        order_timestamp,
        order_status,
        LAG(order_status) OVER (PARTITION BY customer_id ORDER BY order_timestamp) AS prev_status
    FROM orders
)
SELECT
    c.customer_id,
    c.full_name,
    c.city,
    oe.order_id AS repeat_rto_order_id,
    oe.order_timestamp
FROM ordered_events oe
JOIN customers c ON oe.customer_id = c.customer_id
WHERE oe.order_status = 'RTO'
  AND oe.prev_status = 'RTO';


-- Query 5: Product Category Contribution to Total RTO Loss (Window SUM OVER)
WITH category_rto AS (
    SELECT
        p.category,
        SUM(oi.quantity) AS rto_units,
        SUM(oi.quantity * oi.item_price) AS category_rto_value
    FROM orders o
    JOIN order_items oi ON o.order_id = oi.order_id
    JOIN products p ON oi.product_id = p.product_id
    WHERE o.order_status = 'RTO'
    GROUP BY p.category
)
SELECT
    category,
    rto_units,
    category_rto_value,
    ROUND(
        100.0 * category_rto_value / SUM(category_rto_value) OVER (),
        2
    ) AS pct_share_of_total_rto_loss
FROM category_rto
ORDER BY category_rto_value DESC;


-- Query 6: Late-Night COD Risk Analysis (10 PM - 4 AM) vs Daytime Orders
SELECT
    CASE
        WHEN EXTRACT(HOUR FROM order_timestamp) >= 22 OR EXTRACT(HOUR FROM order_timestamp) < 4
            THEN 'Late Night (10 PM - 4 AM)'
        ELSE 'Regular Hours'
    END AS order_window,
    payment_mode,
    COUNT(*) AS total_orders,
    SUM(CASE WHEN order_status = 'RTO' THEN 1 ELSE 0 END) AS rto_orders,
    ROUND(
        100.0 * SUM(CASE WHEN order_status = 'RTO' THEN 1 ELSE 0 END) / COUNT(*),
        2
    ) AS rto_rate_pct
FROM orders
WHERE order_status IN ('DELIVERED', 'RTO')
GROUP BY 1, 2
ORDER BY rto_rate_pct DESC;


-- Query 7: Monthly Cumulative Delivered Net Revenue (Running Total Window Function)
WITH monthly_revenue AS (
    SELECT
        DATE_TRUNC('month', o.order_timestamp)::DATE AS order_month,
        SUM((oi.quantity * oi.item_price) - o.discount_amount) AS net_revenue
    FROM orders o
    JOIN order_items oi ON o.order_id = oi.order_id
    WHERE o.order_status = 'DELIVERED'
    GROUP BY 1
)
SELECT
    order_month,
    net_revenue,
    SUM(net_revenue) OVER (ORDER BY order_month) AS cumulative_net_revenue
FROM monthly_revenue
ORDER BY order_month;