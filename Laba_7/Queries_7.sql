SET search_path = market;
-- 1. Карточка товара с продавцом и категорией
SELECT * FROM catalog ORDER BY product_id LIMIT 5;

-- 2. Товары без отзывов
SELECT p.product_id, p.name
FROM products p LEFT JOIN reviews r USING (product_id)
WHERE r.review_id IS NULL ORDER BY p.product_id LIMIT 10;

-- 3. Прямое наполнение категорий
SELECT * FROM category_stats ORDER BY category_id;

-- 4. Продавцы с выручкой более 10 млн рублей
SELECT s.seller_id, s.name, sum(i.quantity * i.unit_price) AS revenue
FROM sellers s JOIN products p USING (seller_id)
JOIN order_items i USING (product_id) JOIN payments USING (order_id)
GROUP BY s.seller_id HAVING sum(i.quantity * i.unit_price) > 10000000
ORDER BY revenue DESC, seller_id;

-- 5а. Товары дороже средней цены каталога
SELECT product_id, name, price FROM products
WHERE price > (SELECT avg(price) FROM products)
ORDER BY price DESC, product_id LIMIT 10;

-- 5б. Товары из дочерних разделов электроники
SELECT product_id, name FROM products
WHERE category_id IN (SELECT category_id FROM categories WHERE parent_id = 1)
ORDER BY product_id LIMIT 10;

-- 5в. Покупатели с оплатами
SELECT user_id, full_name FROM users u WHERE EXISTS (
    SELECT 1 FROM orders o JOIN payments USING (order_id)
    WHERE o.user_id = u.user_id
) ORDER BY user_id LIMIT 10;

-- 6а. Средний чек по покупателям
WITH receipts AS (
    SELECT o.user_id, o.order_id, sum(i.quantity * i.unit_price) AS total
    FROM orders o JOIN order_items i USING (order_id)
    JOIN payments USING (order_id) GROUP BY o.order_id
)
SELECT user_id, count(*) AS purchases, round(avg(total), 2) AS mean_bill
FROM receipts GROUP BY user_id ORDER BY mean_bill DESC, user_id LIMIT 5;

-- 6б. Путь от корня до каждой категории
WITH RECURSIVE tree AS (
    SELECT category_id, name AS path, 0 AS depth FROM categories WHERE parent_id IS NULL
    UNION ALL
    SELECT c.category_id, t.path || ' / ' || c.name, t.depth + 1
    FROM tree t JOIN categories c ON c.parent_id = t.category_id
)
SELECT * FROM tree ORDER BY path;

SET search_path = market;
-- 1. Ранги при совпадении цен
SELECT * FROM price_ranks WHERE rn <= 12 ORDER BY category_id, rn;

-- 2. Три наиболее дорогих товара в каждой непустой категории
WITH ranked AS (SELECT * FROM price_ranks)
SELECT category_id, product_id, price, rn FROM ranked
WHERE rn <= 3 ORDER BY category_id, rn;

-- 3. Накопленная выручка по датам оплаты в UTC
SELECT day, revenue, sum(revenue) OVER (
    ORDER BY day ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
) AS cumulative FROM daily_sales ORDER BY day;

-- 4. Вклад продавца в выручку категории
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

-- 2. Сравнение JSONB и текста
SELECT product_id, specs -> 'memory_gb' AS memory_json,
       specs ->> 'memory_gb' AS memory_text
FROM products WHERE specs @> '{"memory_gb":512}' ORDER BY product_id LIMIT 5;
ANALYZE products;

EXPLAIN ANALYZE SELECT product_id, name, price FROM products
ORDER BY price DESC, product_id LIMIT 10;
EXPLAIN ANALYZE SELECT product_id, price FROM products
WHERE category_id = 4 ORDER BY price DESC, product_id LIMIT 3;
EXPLAIN ANALYZE SELECT product_id FROM products WHERE specs @> '{"memory_gb":512}';


SELECT seller_revenue(1, '2025-02-01 00:00+00', '2025-03-01 00:00+00');
