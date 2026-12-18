SET search_path = market;
-- 1. Характеристики разных групп товаров
ALTER TABLE products ADD COLUMN IF NOT EXISTS specs jsonb NOT NULL DEFAULT '{}'
    CHECK (jsonb_typeof(specs) = 'object');
DROP INDEX IF EXISTS price_order, category_price, specs_gin;
UPDATE products SET specs = CASE category_id
    WHEN 4 THEN jsonb_build_object('memory_gb', CASE WHEN product_id % 37 = 0 THEN 512 ELSE 128 END)
    WHEN 5 THEN jsonb_build_object('ram_gb', 8 + 8 * (product_id % 3))
    WHEN 6 THEN '{"material":"сталь"}'::jsonb
    WHEN 7 THEN '{"watts":12}'::jsonb
    WHEN 8 THEN '{"max_kg":120}'::jsonb
    WHEN 9 THEN '{"litres":30}'::jsonb
    ELSE specs END;

-- 2. Сравнение JSONB и текста
SELECT product_id, specs -> 'memory_gb' AS memory_json,
       specs ->> 'memory_gb' AS memory_text
FROM products WHERE specs @> '{"memory_gb":512}' ORDER BY product_id LIMIT 5;
ANALYZE products;

-- 3. Планы до индексации
EXPLAIN ANALYZE SELECT product_id, name, price FROM products
ORDER BY price DESC, product_id LIMIT 10;
EXPLAIN ANALYZE SELECT product_id, price FROM products
WHERE category_id = 4 ORDER BY price DESC, product_id LIMIT 3;
EXPLAIN ANALYZE SELECT product_id FROM products WHERE specs @> '{"memory_gb":512}';

-- 4. Индексы и повторное измерение
CREATE INDEX price_order ON products(price DESC, product_id);
CREATE INDEX category_price ON products(category_id, price DESC, product_id);
CREATE INDEX specs_gin ON products USING gin(specs jsonb_path_ops);
ANALYZE products;
EXPLAIN ANALYZE SELECT product_id, name, price FROM products
ORDER BY price DESC, product_id LIMIT 10;
EXPLAIN ANALYZE SELECT product_id, price FROM products
WHERE category_id = 4 ORDER BY price DESC, product_id LIMIT 3;
EXPLAIN ANALYZE SELECT product_id FROM products WHERE specs @> '{"memory_gb":512}';

-- 5. Стоимость записи одинаковых данных в две временные таблицы
BEGIN;
CREATE TEMP TABLE plain ON COMMIT DROP AS SELECT product_id, category_id, price, specs
FROM products WITH NO DATA;
CREATE TEMP TABLE indexed_copy (LIKE plain) ON COMMIT DROP;
CREATE INDEX test_price_order ON indexed_copy(price DESC, product_id);
CREATE INDEX test_category_price ON indexed_copy(category_id, price DESC, product_id);
CREATE INDEX test_specs_gin ON indexed_copy USING gin(specs jsonb_path_ops);
EXPLAIN ANALYZE INSERT INTO plain SELECT product_id, category_id, price, specs FROM products;
EXPLAIN ANALYZE INSERT INTO indexed_copy SELECT product_id, category_id, price, specs FROM products;
COMMIT;
