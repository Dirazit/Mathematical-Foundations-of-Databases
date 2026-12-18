SET search_path = market;
BEGIN;
-- 1. Оформление заказа с несколькими позициями
CREATE OR REPLACE FUNCTION place_order(buyer bigint, addr bigint, items jsonb)
RETURNS bigint LANGUAGE plpgsql SET search_path = market, pg_temp AS $$
DECLARE
    id bigint;
    item record;
    cost numeric;
BEGIN
    IF items IS NULL OR jsonb_typeof(items) <> 'array' OR items = '[]' THEN
        RAISE EXCEPTION 'Нужен непустой список товаров';
    END IF;
    INSERT INTO orders(user_id, address_id, status)
    VALUES (buyer, addr, 'placed') RETURNING order_id INTO id;
    FOR item IN SELECT * FROM jsonb_to_recordset(items)
        AS x(product_id bigint, qty integer) ORDER BY product_id
    LOOP
        IF item.qty IS NULL OR item.qty <= 0 THEN
            RAISE EXCEPTION 'Количество должно быть положительным';
        END IF;
        SELECT price INTO cost FROM products
        WHERE product_id = item.product_id AND active FOR SHARE;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Товар % недоступен', item.product_id;
        END IF;
        UPDATE stock SET quantity = quantity - item.qty
        WHERE product_id = item.product_id AND quantity >= item.qty;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Недостаточно товара %', item.product_id USING ERRCODE = 'P1001';
        END IF;
        INSERT INTO order_items VALUES (id, item.product_id, item.qty, cost);
    END LOOP;
    RETURN id;
END;
$$;

-- 2. Выручка за полуоткрытый период
CREATE OR REPLACE FUNCTION seller_revenue(sid bigint, since_at timestamptz, until_at timestamptz)
RETURNS numeric LANGUAGE plpgsql STABLE SET search_path = market, pg_temp AS $$
DECLARE total numeric;
BEGIN
    SELECT sum(i.quantity * i.unit_price) INTO total
    FROM order_items i JOIN products p USING (product_id)
    JOIN payments USING (order_id)
    WHERE p.seller_id = sid AND paid_at >= since_at AND paid_at < until_at;
    RETURN coalesce(total, 0);
END;
$$;

-- 3. История изменения цен
CREATE TABLE IF NOT EXISTS price_log (
    event_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id bigint NOT NULL REFERENCES products,
    old_price numeric(12,2) NOT NULL,
    new_price numeric(12,2) NOT NULL,
    changed_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE OR REPLACE FUNCTION log_price() RETURNS trigger
LANGUAGE plpgsql SET search_path = market, pg_temp AS $$
BEGIN
    INSERT INTO price_log(product_id, old_price, new_price)
    VALUES (NEW.product_id, OLD.price, NEW.price);
    RETURN NEW;
END;
$$;
CREATE OR REPLACE TRIGGER price_change AFTER UPDATE OF price ON products
FOR EACH ROW WHEN (OLD.price IS DISTINCT FROM NEW.price) EXECUTE FUNCTION log_price();

-- 4. Счётчик отзывов с учётом переноса между товарами
ALTER TABLE products ADD COLUMN IF NOT EXISTS review_count bigint NOT NULL DEFAULT 0
    CHECK (review_count >= 0);
LOCK TABLE reviews IN SHARE ROW EXCLUSIVE MODE;
WITH counts AS (
    SELECT p.product_id, count(r.review_id) AS n
    FROM products p LEFT JOIN reviews r USING (product_id) GROUP BY p.product_id
)
UPDATE products p SET review_count = c.n FROM counts c
WHERE p.product_id = c.product_id AND p.review_count <> c.n;

CREATE OR REPLACE FUNCTION count_reviews() RETURNS trigger
LANGUAGE plpgsql SET search_path = market, pg_temp AS $$
BEGIN
    IF TG_OP <> 'INSERT' THEN
        UPDATE products SET review_count = review_count - 1 WHERE product_id = OLD.product_id;
    END IF;
    IF TG_OP <> 'DELETE' THEN
        UPDATE products SET review_count = review_count + 1 WHERE product_id = NEW.product_id;
    END IF;
    RETURN NULL;
END;
$$;
CREATE OR REPLACE TRIGGER review_change AFTER INSERT OR DELETE OR UPDATE OF product_id
ON reviews FOR EACH ROW EXECUTE FUNCTION count_reviews();
COMMIT;

-- 5. Фиксация заказа и проверка остатков
SELECT seller_revenue(1, '2025-02-01 00:00+00', '2025-03-01 00:00+00');
SELECT * FROM stock WHERE product_id IN (1,2) ORDER BY product_id;
BEGIN;
SELECT place_order(1, 1, '[{"product_id":1,"qty":2},{"product_id":2,"qty":1}]');
COMMIT;
SELECT * FROM stock WHERE product_id IN (1,2) ORDER BY product_id;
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
