-- Лабораторная работа № 2. Только чтение, без очистки данных.
-- 1. Получить уникальные пары продавца и категории с псевдонимами.
SELECT DISTINCT seller_id AS "Продавец", category_id AS "Категория"
FROM market.products
ORDER BY seller_id, category_id;

-- 2. Найти активные смартфоны до 2 000 руб. и ноутбуки до 3 000 руб.
SELECT product_id, name, category_id, price
FROM market.products
WHERE active AND ((category_id = 4 AND price <= 2000)
               OR (category_id = 5 AND price <= 3000))
ORDER BY category_id, product_id;

-- 3. Найти товары в диапазоне от 2 000 до 2 020 руб. включительно.
SELECT product_id, name, price
FROM market.products
WHERE price BETWEEN 2000 AND 2020
ORDER BY product_id;

-- 4. Отобрать товары для кухни и освещения.
SELECT product_id, name, category_id
FROM market.products
WHERE category_id IN (6, 7)
ORDER BY product_id;

-- 5. Найти карточки, название которых начинается со слова «Рюкзак».
SELECT product_id, name, sku
FROM market.products
WHERE name LIKE 'Рюкзак %'
ORDER BY product_id;

-- 6. Найти товары без описания.
SELECT product_id, name, description
FROM market.products
WHERE description IS NULL
ORDER BY product_id;

-- 7. Отсортировать товары по цене по убыванию, при равенстве по номеру по возрастанию.
SELECT product_id, name, price
FROM market.products
ORDER BY price DESC, product_id ASC;

-- 8. Вывести первую страницу товаров.
SELECT product_id, name, price
FROM market.products
ORDER BY product_id
LIMIT 5 OFFSET 0;

-- 9. Вывести вторую страницу товаров.
SELECT product_id, name, price
FROM market.products
ORDER BY product_id
LIMIT 5 OFFSET 5;
