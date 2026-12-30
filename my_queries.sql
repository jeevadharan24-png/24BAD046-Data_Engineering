-- 24ADI008 Lab 1 · Exercise 2: my answers
-- Name:            Roll number:
-- Write each query under its heading, run it in psql or pgAdmin, and check it against the "Check" column of the manual.

-- Q1 Revenue per restaurant (delivered orders only), highest first

SELECT
    r.name AS restaurant,
    COUNT(*) AS total_orders,
    SUM(ot.order_amount) AS total_revenue
FROM order_totals ot
JOIN restaurants r
    ON ot.restaurant_id = r.restaurant_id
WHERE ot.status = 'DELIVERED'
GROUP BY r.name
ORDER BY total_revenue DESC;

-- Q2 Loyal customers: 20 or more delivered orders
SELECT
    c.customer_id,
    c.name,
    COUNT(*) AS delivered_orders
FROM order_totals ot
JOIN customers c
    ON ot.customer_id = c.customer_id
WHERE ot.status = 'DELIVERED'
GROUP BY c.customer_id, c.name
HAVING COUNT(*) >= 20
ORDER BY delivered_orders DESC;
-- Q3 Dishes that were never ordered

SELECT
    d.dish_id,
    d.dish_name AS dish_name
FROM dishes d
LEFT JOIN order_items oi
    ON d.dish_id = oi.dish_id
WHERE oi.dish_id IS NULL
ORDER BY d.dish_id;

-- Q4 Average order value by customer segment (use a CTE)
WITH customer_orders AS (
    SELECT
        c.segment,
        ot.order_amount
    FROM order_totals ot
    JOIN customers c
        ON ot.customer_id = c.customer_id
    WHERE ot.status = 'DELIVERED'
)
SELECT
    segment,
    COUNT(*) AS total_orders,
    ROUND(AVG(order_amount), 2) AS avg_order_value
FROM customer_orders
GROUP BY segment
ORDER BY avg_order_value DESC;

-- Q5 Top 2 dishes by quantity sold within each restaurant (RANK window)
WITH dish_sales AS (
    SELECT
        r.name AS restaurant,
        d.dish_name AS dish_name,
        SUM(oi.qty) AS qty_sold
    FROM order_items oi
    JOIN dishes d
        ON oi.dish_id = d.dish_id
    JOIN restaurants r
        ON d.restaurant_id = r.restaurant_id
    GROUP BY r.name, d.dish_name
),
ranked_dishes AS (
    SELECT
        restaurant,
        dish_name,
        qty_sold,
        RANK() OVER (
            PARTITION BY restaurant
            ORDER BY qty_sold DESC
        ) AS dish_rank
    FROM dish_sales
)
SELECT
    restaurant,
    dish_name,
    qty_sold
FROM ranked_dishes
WHERE dish_rank <= 2
ORDER BY restaurant, dish_rank;
-- Q6: Daily revenue and running total
SELECT
    order_ts::date AS day,
    SUM(order_amount) AS revenue,
    SUM(SUM(order_amount)) OVER (
        ORDER BY order_ts::date
    ) AS running_revenue
FROM order_totals
WHERE status = 'DELIVERED'
GROUP BY order_ts::date
ORDER BY day;
-- Q7 Day-over-day change in order count (LAG)
WITH daily_orders AS (
    SELECT
        order_ts::date AS day,
        COUNT(*) AS total_orders
    FROM order_totals
    GROUP BY order_ts::date
)
SELECT
    day,
    total_orders,
    total_orders - LAG(total_orders) OVER (
        ORDER BY day
    ) AS order_change,
    ROUND(
        100.0 * (
            total_orders - LAG(total_orders) OVER (ORDER BY day)
        ) / NULLIF(
            LAG(total_orders) OVER (ORDER BY day), 0
        ), 2
    ) AS percentage_change
FROM daily_orders
ORDER BY day;
-- Q8 Delivery speed bands per vehicle type
SELECT
    r.vehicle,
    COUNT(*) FILTER (
        WHERE ot.delivery_minutes <= 25
    ) AS fast_orders,
    COUNT(*) FILTER (
        WHERE ot.delivery_minutes BETWEEN 26 AND 40
    ) AS normal_orders,
    COUNT(*) FILTER (
        WHERE ot.delivery_minutes > 40
    ) AS late_orders,
    ROUND(AVG(ot.delivery_minutes), 1) AS avg_delivery_minutes
FROM order_totals ot
JOIN riders r
    ON ot.rider_id = r.rider_id
WHERE ot.status = 'DELIVERED'
GROUP BY r.vehicle
ORDER BY r.vehicle;
-- Q9 Big orders: more than twice the customer's own average order value
WITH customer_avg AS (
    SELECT
        customer_id,
        AVG(order_amount) AS avg_order_amount
    FROM order_totals
    WHERE status = 'DELIVERED'
    GROUP BY customer_id
)
SELECT
    ot.order_id,
    ot.customer_id,
    ot.order_amount
FROM order_totals ot
JOIN customer_avg ca
    ON ot.customer_id = ca.customer_id
WHERE ot.status = 'DELIVERED'
AND ot.order_amount > 2 * ca.avg_order_amount
ORDER BY ot.order_amount DESC;
-- Q10 Revenue by city and cuisine with subtotals (ROLLUP)
SELECT
    r.city,
    r.cuisine,
    SUM(ot.order_amount) AS total_revenue
FROM order_totals ot
JOIN restaurants r
    ON ot.restaurant_id = r.restaurant_id
WHERE ot.status = 'DELIVERED'
GROUP BY ROLLUP (r.city, r.cuisine)
ORDER BY r.city NULLS LAST, r.cuisine NULLS LAST;
-- C1 (challenge) Busiest hour on weekdays and on weekends
WITH hourly_orders AS (
    SELECT
        CASE
            WHEN EXTRACT(DOW FROM order_ts) IN (0, 6)
            THEN 'Weekend'
            ELSE 'Weekday'
        END AS day_type,
        EXTRACT(HOUR FROM order_ts) AS order_hour,
        COUNT(*) AS total_orders
    FROM order_totals
    GROUP BY day_type, order_hour
),
ranked_hours AS (
    SELECT
        day_type,
        order_hour,
        total_orders,
        RANK() OVER (
            PARTITION BY day_type
            ORDER BY total_orders DESC
        ) AS hour_rank
    FROM hourly_orders
)
SELECT
    day_type,
    order_hour,
    total_orders
FROM ranked_hours
WHERE hour_rank = 1
ORDER BY day_type DESC;
-- C2 (challenge) Each rider's share of all delivered orders
SELECT
    r.rider_id,
    r.name AS rider_name,
    COUNT(*) AS delivered_orders,
    ROUND(
        100.0 * COUNT(*) /
        (SELECT COUNT(*)
         FROM order_totals
         WHERE status = 'DELIVERED'),
        2
    ) AS order_share_percentage
FROM order_totals ot
JOIN riders r
    ON ot.rider_id = r.rider_id
WHERE ot.status = 'DELIVERED'
GROUP BY r.rider_id, r.name
ORDER BY delivered_orders DESC;