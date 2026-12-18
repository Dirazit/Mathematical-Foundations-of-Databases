SET search_path = market;
-- 1. Карточка товара с продавцом и категорией
CREATE OR REPLACE VIEW catalog AS
SELECT p.product_id, p.name, c.name AS category, s.name AS seller, p.price
FROM products p JOIN categories c USING (category_id)
JOIN sellers s USING (seller_id);

SELECT * FROM catalog ORDER BY product_id LIMIT 5;

-- 2. Товары без отзывов
SELECT p.product_id, p.name
FROM products p LEFT JOIN reviews r USING (product_id)
WHERE r.review_id IS NULL ORDER BY p.product_id LIMIT 10;

-- 3. Прямое наполнение категорий
CREATE OR REPLACE VIEW category_stats AS
SELECT c.category_id, c.name, count(p.product_id) AS items,
       round(avg(p.price), 2) AS mean_price
FROM categories c LEFT JOIN products p USING (category_id)
GROUP BY c.category_id;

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
