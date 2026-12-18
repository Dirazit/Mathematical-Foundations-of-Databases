SET search_path = market;
-- Сверка оплат, состава заказов и числа отзывов
WITH bills AS (
    SELECT order_id, count(*) AS lines, sum(quantity * unit_price) AS total
    FROM order_items GROUP BY order_id
)
SELECT count(*) AS orders,
       count(*) FILTER (WHERE lines IS DISTINCT FROM 2) AS wrong_lines,
       count(*) FILTER (WHERE (status = 'paid') <> (payment_id IS NOT NULL)
           OR (payment_id IS NOT NULL AND amount IS DISTINCT FROM total)) AS wrong_payments
FROM orders LEFT JOIN bills USING (order_id) LEFT JOIN payments USING (order_id);

SELECT count(*) AS products, count(*) FILTER (WHERE review_count <> coalesce(n,0)) AS wrong_counts
FROM products LEFT JOIN (SELECT product_id, count(*) AS n FROM reviews GROUP BY product_id) r
USING (product_id);

BEGIN;
SELECT place_order(1,1,'[{"product_id":1,"qty":2},{"product_id":2,"qty":1}]');
SET CONSTRAINTS ALL IMMEDIATE;
UPDATE products SET price = price + 10 WHERE product_id = 1;
SELECT product_id, old_price, new_price FROM price_log ORDER BY event_id DESC LIMIT 1;
ROLLBACK;
SELECT count(*) AS orders_before_error FROM orders;

-- 6. Ошибка на второй позиции и откат транзакции
BEGIN;
UPDATE products SET price = price + 10 WHERE product_id = 1;
DO $$
BEGIN
    PERFORM place_order(1, 1, '[{"product_id":1,"qty":1},{"product_id":2,"qty":999999}]');
    RAISE EXCEPTION 'Ожидался отказ';
EXCEPTION WHEN SQLSTATE 'P1001' THEN
    RAISE NOTICE '%', SQLERRM;
END;
$$;
SELECT * FROM stock WHERE product_id IN (1,2) ORDER BY product_id;
SELECT count(*) AS orders_after_error FROM orders;
SELECT product_id, old_price, new_price FROM price_log ORDER BY event_id DESC LIMIT 1;
ROLLBACK;
SELECT price, (SELECT count(*) FROM price_log) AS events FROM products WHERE product_id = 1;

-- 7. Проверка счётчика без сохранения тестового отзыва
BEGIN;
INSERT INTO reviews(product_id, user_id, rating) VALUES (6001, 1, 5);
SELECT product_id, review_count FROM products WHERE product_id = 6001;
UPDATE reviews SET product_id = 6002 WHERE product_id = 6001 AND user_id = 1;
SELECT product_id, review_count FROM products WHERE product_id IN (6001,6002) ORDER BY product_id;
DELETE FROM reviews WHERE product_id = 6002 AND user_id = 1;
SELECT product_id, review_count FROM products WHERE product_id = 6002;
ROLLBACK;
