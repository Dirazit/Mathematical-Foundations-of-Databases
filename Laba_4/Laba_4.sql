SET search_path = market;
-- 1. Ранги при совпадении цен
CREATE OR REPLACE VIEW price_ranks AS
SELECT category_id, product_id, price,
       row_number() OVER (PARTITION BY category_id ORDER BY price DESC, product_id) AS rn,
       rank() OVER w AS r, dense_rank() OVER w AS dr
FROM products WINDOW w AS (PARTITION BY category_id ORDER BY price DESC);

SELECT * FROM price_ranks WHERE rn <= 12 ORDER BY category_id, rn;

-- 2. Три наиболее дорогих товара в каждой непустой категории
WITH ranked AS (SELECT * FROM price_ranks)
SELECT category_id, product_id, price, rn FROM ranked
WHERE rn <= 3 ORDER BY category_id, rn;

-- 3. Накопленная выручка по датам оплаты в UTC
CREATE OR REPLACE VIEW daily_sales AS
SELECT (paid_at AT TIME ZONE 'UTC')::date AS day, sum(amount) AS revenue
FROM payments GROUP BY 1;

SELECT day, revenue, sum(revenue) OVER (
    ORDER BY day ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
) AS cumulative FROM daily_sales ORDER BY day;

-- 4. Вклад продавца в выручку категории
CREATE OR REPLACE VIEW seller_sales AS
SELECT category_id, seller_id, sum(quantity * unit_price) AS revenue
FROM products JOIN order_items USING (product_id) JOIN payments USING (order_id)
GROUP BY category_id, seller_id;

SELECT *, round(100 * revenue / sum(revenue) OVER (PARTITION BY category_id), 3) AS pct
FROM seller_sales ORDER BY category_id, seller_id;

-- 5. Соседние дни продаж и абсолютный прирост
SELECT day, revenue, lag(revenue) OVER w AS previous, lead(revenue) OVER w AS following_day,
       revenue - lag(revenue) OVER w AS growth
FROM daily_sales WINDOW w AS (ORDER BY day) ORDER BY day;

-- 6. Те же доли через группировку и соединение
WITH totals AS (
    SELECT category_id, sum(revenue) AS total FROM seller_sales GROUP BY category_id
)
SELECT s.*, round(100 * revenue / total, 3) AS pct
FROM seller_sales s JOIN totals USING (category_id) ORDER BY category_id, seller_id;
