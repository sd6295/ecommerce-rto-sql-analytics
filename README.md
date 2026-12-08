# ecommerce-rto-sql-analytics
# E-Commerce Order & Return-to-Origin (RTO) Risk Analytics

A relational database schema and analytical SQL query suite designed to investigate Cash-on-Delivery (COD) Return-to-Origin (RTO) risk, high-risk delivery pincodes, repeat-returner behavior, and revenue leakage in e-commerce operations.

## Database Schema (3NF)

The schema follows Third Normal Form (3NF) with foreign-key referential integrity, domain constraints (`CHECK`), and composite indexes on high-cardinality filter/join columns:

- **`customers`**: Stores customer profile details, registration dates, and home locations (`customer_id` PK).
- **`products`**: Catalog of SKUs, categories, and unit prices (`product_id` PK).
- **`orders`**: Order-level transaction metadata including timestamps, `payment_mode` (`COD`, `UPI`, `CARD`, `NETBANKING`), `order_status` (`DELIVERED`, `RTO`, `CANCELLED`, `IN_TRANSIT`), shipping pincodes, and discounts (`order_id` PK, `customer_id` FK).
- **`order_items`**: Line-item breakdown linking orders to purchased products and quantities (`order_item_id` PK, `order_id` FK, `product_id` FK).

## Analytical Queries Included

1. **RTO Rate & Blocked GMV by Payment Mode**: Uses conditional aggregation (`CASE WHEN`) and `NULLIF` to compare RTO percentages and blocked revenue across COD and prepaid channels.
2. **High-Risk Pincode Ranking**: Uses a Common Table Expression (CTE) and `DENSE_RANK()` to rank shipping pincodes by RTO rate and volume.
3. **Sequential Customer Order Tracking**: Uses `LAG()` and `ROW_NUMBER()` partitioned by `customer_id` to trace each customer's order sequence and prior delivery outcome.
4. **Repeat RTO Offender Detection**: Combines CTEs with `LAG()` to flag customers exhibiting consecutive RTO deliveries.
5. **Category-Wise RTO Loss Share**: Uses window aggregation (`SUM(...) OVER ()`) to compute each product category's percentage contribution to total RTO value.
6. **Late-Night vs. Regular Hours COD Risk**: Extracts order hour (`EXTRACT(HOUR FROM ...)`) to quantify RTO spikes on late-night (10 PM – 4 AM) COD orders.
7. **Cumulative Monthly Delivered Revenue**: Uses `DATE_TRUNC` and a running window sum (`SUM(...) OVER (ORDER BY ...)`) to track net realized revenue growth.

## How to Run

1. Open any PostgreSQL client (`psql`, pgAdmin, DBeaver) or an online PostgreSQL sandbox (such as DB Fiddle).
2. Execute `ecommerce_rto_analytics.sql` to create the tables, indexes, and sample seed records, and run the 7 analytical queries.