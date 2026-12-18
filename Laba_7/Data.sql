BEGIN;
SET LOCAL search_path TO Market, public;
SET LOCAL TIME ZONE 'UTC';
INSERT INTO users (email, full_name, created_at)
SELECT 'user' || i || '@example.test', 'Пользователь ' || i, '2025-01-01'
FROM generate_series(1, 1200) AS g(i) ORDER BY i;

INSERT INTO sellers (owner_id, name)
SELECT i, 'Магазин ' || i FROM generate_series(1, 40) AS g(i) ORDER BY i;

INSERT INTO categories (name) VALUES ('Электроника'), ('Дом'), ('Спорт');
INSERT INTO categories (parent_id, name) VALUES
    (1, 'Смартфоны'), (1, 'Ноутбуки'), (2, 'Кухня'),
    (2, 'Освещение'), (3, 'Фитнес'), (3, 'Туризм');

INSERT INTO products (seller_id, category_id, sku, name, description, price, active)
SELECT 1 + i % 40, 4 + (i / 40) % 6, 'SKU-' || i,
       CASE (i / 40) % 6 WHEN 0 THEN 'Смартфон' WHEN 1 THEN 'Ноутбук'
         WHEN 2 THEN 'Посуда' WHEN 3 THEN 'Лампа'
         WHEN 4 THEN 'Тренажёр' ELSE 'Рюкзак' END || ' ' || i,
       CASE WHEN i % 7 <> 0 THEN 'Карточка товара ' || i END,
       500 + ((i * 37) % 1000) * 10, i % 17 <> 0
FROM generate_series(1, 30000) AS g(i) ORDER BY i;

INSERT INTO stock SELECT product_id, 100 + product_id % 50 FROM products;
INSERT INTO carts (user_id, created_at)
SELECT user_id, '2025-01-01' FROM users ORDER BY user_id;
INSERT INTO cart_items
SELECT cart_id, 1 + (cart_id * 19) % 30000, 1 + cart_id % 3 FROM carts;

INSERT INTO addresses (user_id, city, street_address, postal_code)
SELECT user_id, 'Москва', 'Учебная улица, ' || user_id, '101000'
FROM users ORDER BY user_id;

INSERT INTO orders (user_id, address_id, ordered_at, status)
SELECT a.user_id, a.address_id,
       timestamptz '2025-02-01 00:00+00' + (i % 120) * interval '1 day'
           + (i % 86400) * interval '1 second',
       CASE WHEN i % 13 = 0 THEN 'cancelled' ELSE 'paid' END
FROM generate_series(1, 20000) AS g(i)
JOIN addresses a ON a.user_id = 1 + i % 1200
ORDER BY i;

INSERT INTO order_items
SELECT o.order_id, p.product_id, 1 + o.order_id % 3, p.price
FROM orders o
CROSS JOIN generate_series(0, 1) AS j
JOIN products p ON p.product_id = 1 + (o.order_id * 31 + j * 97) % 30000;

INSERT INTO payments (order_id, amount, paid_at)
SELECT o.order_id, sum(i.quantity * i.unit_price), o.ordered_at + interval '5 minutes'
FROM orders o JOIN order_items i USING (order_id)
WHERE o.status = 'paid' GROUP BY o.order_id ORDER BY o.order_id;

INSERT INTO deliveries (order_id, tracking_code, status)
SELECT order_id, 'TRACK-' || order_id,
       CASE WHEN order_id % 4 = 0 THEN 'shipped' ELSE 'delivered' END
FROM payments ORDER BY order_id;

INSERT INTO reviews (product_id, user_id, rating, comment, created_at)
SELECT i, 1 + i % 1200, 1 + i % 5, 'Учебный отзыв', timestamptz '2025-03-01 00:00+00'
FROM generate_series(1, 6000) AS g(i)
UNION ALL
SELECT i, 1 + (i + 1) % 1200, 1 + (i + 2) % 5, 'Второй учебный отзыв', timestamptz '2025-03-02 00:00+00'
FROM generate_series(1, 6000, 3) AS g(i);
UPDATE products SET specs = CASE category_id
    WHEN 4 THEN jsonb_build_object('memory_gb', CASE WHEN product_id % 37 = 0 THEN 512 ELSE 128 END)
    WHEN 5 THEN jsonb_build_object('ram_gb', 8 + 8 * (product_id % 3))
    WHEN 6 THEN '{"material":"сталь"}'::jsonb
    WHEN 7 THEN '{"watts":12}'::jsonb
    WHEN 8 THEN '{"max_kg":120}'::jsonb
    WHEN 9 THEN '{"litres":30}'::jsonb
    ELSE specs END;

COMMIT;
ANALYZE Market.products;
ANALYZE Market.orders;
ANALYZE Market.order_items;
