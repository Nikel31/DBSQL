USE `shop_lab5`;
SET SQL_SAFE_UPDATES = 0;

DROP TABLE IF EXISTS `raw_receipts`;
CREATE TABLE `raw_receipts` (
    `id` INT,
    `product_name` VARCHAR(150),
    `category` VARCHAR(100),
    `unit` VARCHAR(20),
    `price` VARCHAR(50),
    `quantity` VARCHAR(50),
    `doc_date` VARCHAR(50),
    `supplier` VARCHAR(100)
);

-- 1) load data
LOAD DATA INFILE 'C:/Users/s317ws14/Desktop/csv-sql4.csv'
INTO TABLE `raw_receipts`
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ';'
LINES TERMINATED BY '\r\n'
IGNORE 1 LINES
(@id, @product_name, @category, @unit, @price, @quantity, @doc_date, @supplier)
SET
    `id`           = NULLIF(TRIM(@id), ''),
    `product_name` = NULLIF(TRIM(@product_name), ''),
    `category`     = NULLIF(TRIM(@category), ''),
    `unit`         = NULLIF(TRIM(@unit), ''),
    `price`        = NULLIF(TRIM(@price), ''),
    `quantity`     = NULLIF(TRIM(@quantity), ''),
    `doc_date`     = NULLIF(TRIM(@doc_date), ''),
    `supplier`     = NULLIF(TRIM(@supplier), '');

-- 2) проверка на пропуски и дубликаты
SELECT
    `id`,
    `product_name`,
    ISNULL(`price`) AS is_price_null,
    ISNULL(`supplier`) AS is_supplier_null,
    COALESCE(`price`, 'ПРОПУСК ЦЕНЫ') AS price_status,
    COALESCE(`supplier`, 'Неизвестный поставщик') AS supplier_status
FROM `raw_receipts`
WHERE `price` IS NULL OR `supplier` IS NULL OR `quantity` IS NULL;

SELECT
    LOWER(TRIM(`product_name`)) AS norm_name,
    LOWER(TRIM(`category`)) AS norm_cat,
    `price`,
    `quantity`,
    COUNT(*) AS dup_count
FROM `raw_receipts`
GROUP BY norm_name, norm_cat, `price`, `quantity`
HAVING COUNT(*) > 1;

-- удаление дубликатов (оставляем запись с минимальным id)
DELETE r1
FROM `raw_receipts` r1
INNER JOIN `raw_receipts` r2
WHERE r1.`id` > r2.`id`
  AND LOWER(TRIM(r1.`product_name`)) <=> LOWER(TRIM(r2.`product_name`))
  AND LOWER(TRIM(r1.`category`)) <=> LOWER(TRIM(r2.`category`))
  AND r1.`price` <=> r2.`price`
  AND r1.`quantity` <=> r2.`quantity`;


-- 3)Преобразование типов данных (CONVERT, REPLACE, STR_TO_DATE)
DROP TABLE IF EXISTS `clean_receipts`;
CREATE TABLE `clean_receipts` AS
SELECT
    `id`,
    `product_name`,
    `category`,
    `unit`,
    CONVERT(REPLACE(`price`, ',', '.'), DECIMAL(12, 2)) AS `price`,
    CONVERT(`quantity`, UNSIGNED INTEGER) AS `quantity`,
    CASE
        WHEN `doc_date` LIKE '____-__-__' THEN STR_TO_DATE(`doc_date`, '%Y-%m-%d')
        WHEN `doc_date` LIKE '__.__.____' THEN STR_TO_DATE(`doc_date`, '%d.%m.%Y')
        WHEN `doc_date` LIKE '__/__/____' THEN STR_TO_DATE(`doc_date`, '%d/%m/%Y')
        WHEN `doc_date` LIKE '__/__/__'   THEN STR_TO_DATE(`doc_date`, '%d/%m/%y')
    END AS `doc_date`,
    `supplier`
FROM `raw_receipts`;


-- 4) Опистаельные статистики
-- среднее, ст откл, мин, макс, сумма
SELECT
    COUNT(`price`) AS total_rows,
    ROUND(AVG(`price`), 2) AS mean_price,
    ROUND(STDDEV(`price`), 2) AS stddev_price,
    MIN(`price`) AS min_price,
    MAX(`price`) AS max_price,
    SUM(`price`) AS sum_price
FROM `clean_receipts`;

-- Мода
SELECT `price` AS mode_price, COUNT(*) AS frequency
FROM `clean_receipts`
GROUP BY `price`
ORDER BY frequency DESC
LIMIT 1;

-- Медиана и квартили
WITH quartiles AS (
    SELECT
        `price`,
        NTILE(4) OVER (ORDER BY `price`) AS q_group
    FROM `clean_receipts`
)
SELECT
    MAX(CASE WHEN q_group = 1 THEN `price` END) AS Q1_25_percent,
    MAX(CASE WHEN q_group = 2 THEN `price` END) AS Q2_Median_50_percent,
    MAX(CASE WHEN q_group = 3 THEN `price` END) AS Q3_75_percent
FROM quartiles;

--оконные функции
-- 5) товары по цене внутри каждой категории (DENSE_RANK)
SELECT
    `category`,
    `product_name`,
    `price`,
    DENSE_RANK() OVER (PARTITION BY `category` ORDER BY `price` DESC) AS price_rank_in_cat
FROM `clean_receipts`;

-- 6) разбивка позиций на 3 ценовых сегмента (NTILE)
SELECT
    `product_name`,
    `price`,
    NTILE(3) OVER (ORDER BY `price`) AS price_segment
FROM `clean_receipts`;

-- 7) проверка на выбросы (3 сигмы)
WITH stats AS (
    SELECT
        AVG(`price`) AS avg_price,
        STDDEV(`price`) AS std_price,
        AVG(`quantity`) AS avg_qty,
        STDDEV(`quantity`) AS std_qty
    FROM `clean_receipts`
)
SELECT
    c.`id`,
    c.`product_name`,
    c.`price`,
    c.`quantity`,
    CASE
        WHEN c.`price` > s.avg_price + 3 * s.std_price THEN 'Выброс по цене'
        WHEN c.`quantity` > s.avg_qty + 3 * s.std_qty THEN 'Выброс по количеству'
        ELSE 'Норма'
    END AS anomaly_status
FROM `clean_receipts` c
CROSS JOIN stats s
WHERE c.`price` > s.avg_price + 3 * s.std_price
   OR c.`quantity` > s.avg_qty + 3 * s.std_qty;
