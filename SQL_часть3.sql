-- Лабораторная работа №5. Часть 3
USE `shop_lab5`;

-- журнал для процедур статистики
CREATE TABLE IF NOT EXISTS `stats_log` (
    `log_id`   INT AUTO_INCREMENT PRIMARY KEY,
    `stat_date` DATE,
    `tbl`      VARCHAR(50),
    `col`      VARCHAR(50),
    `avg`  DECIMAL(14,2),
    `sum`  DECIMAL(16,2),
    `min`  DECIMAL(14,2),
    `max`  DECIMAL(14,2)
);

-- 1. Процедуры (2)
-- avg,sum,min,max для цен

DROP PROCEDURE IF EXISTS `proc_stats_products`;
DELIMITER $$
CREATE PROCEDURE `proc_stats_products`()
BEGIN
    INSERT INTO `stats_log`(stat_date,tbl,col,avg,sum,min,max)
    SELECT CURDATE(), 'products', 'retail_price',
           AVG(`retail_price`), SUM(`retail_price`),
           MIN(`retail_price`), MAX(`retail_price`)
      FROM `products`;
END$$
DELIMITER ;

-- avg,sum,min,max для товраов на складе

DROP PROCEDURE IF EXISTS `proc_stats_stock`;
DELIMITER $$
CREATE PROCEDURE `proc_stats_stock`()
BEGIN
    INSERT INTO `stats_log`(stat_date,tbl,col,avg,sum,min,max)
    SELECT CURDATE(), 'warehouse', 'curr_stock',
           AVG(`curr_stock`), SUM(`curr_stock`),
           MIN(`curr_stock`), MAX(`curr_stock`)
      FROM `warehouse`;
END$$
DELIMITER ;

-- 2. Функции (2)
-- кол-во товаров в выбранной категории

DROP FUNCTION IF EXISTS `func_products_in_cat`;
DELIMITER $$
CREATE FUNCTION `func_products_in_cat`(cat BIGINT) RETURNS INT
DETERMINISTIC READS SQL DATA
BEGIN
    DECLARE cnt INT;
    SELECT COUNT(*) INTO cnt FROM `products` WHERE `category_id` = cat;
    RETURN cnt;
END$$
DELIMITER ;

-- число оплаченных заказов и заказов в обработке

DROP FUNCTION IF EXISTS `funcn_sales_by_status`;
DELIMITER $$
CREATE FUNCTION `func_sales_by_status`(st VARCHAR(30)) RETURNS INT
DETERMINISTIC READS SQL DATA
BEGIN
    DECLARE cnt INT;
    SELECT COUNT(*) INTO cnt FROM `sales` WHERE `status` = st;
    RETURN cnt;
END$$
DELIMITER ;

-- 3. Триггеры (2) 
-- таблица счётчик

CREATE TABLE IF NOT EXISTS `cat_count` (
    `category_id` BIGINT PRIMARY KEY,
    `cnt`         INT DEFAULT 0
);

-- начальное заполнение счётчика

INSERT INTO `cat_count`(category_id, cnt)
SELECT category_id, COUNT(*) FROM `products` GROUP BY category_id
ON DUPLICATE KEY UPDATE cnt = VALUES(cnt);

-- тригер на добавление товара в счётчик

DROP TRIGGER IF EXISTS `trg_prod_ins`;
DELIMITER $$
CREATE TRIGGER `trg_prod_ins` AFTER INSERT ON `products`
FOR EACH ROW
BEGIN
    INSERT INTO `cat_count`(category_id, cnt) VALUES (NEW.category_id, 1)
    ON DUPLICATE KEY UPDATE cnt = cnt + 1;
END$$
DELIMITER ;

-- тригер на удаление товара

DROP TRIGGER IF EXISTS `trg_prod_del`;
DELIMITER $$
CREATE TRIGGER `trg_prod_del` AFTER DELETE ON `products`
FOR EACH ROW
BEGIN
    UPDATE `cat_count` SET cnt = GREATEST(cnt - 1, 0)
     WHERE category_id = OLD.category_id;
END$$
DELIMITER ;

-- 4. Курсоры (2)
-- пустаяс тпблица для бекапа products

DROP TABLE IF EXISTS `products_bkp`;
CREATE TABLE `products_bkp` AS
    SELECT product_id, article, product_name, retail_price FROM `products` WHERE 1=0;
ALTER TABLE `products_bkp` ADD COLUMN bkp_date DATETIME;

-- при вызове построчно копирует в бекап products

DROP PROCEDURE IF EXISTS `bkp_products`;
DELIMITER $$
CREATE PROCEDURE `bkp_products`()
BEGIN
    DECLARE done INT DEFAULT 0;
    DECLARE id INT;
    DECLARE art VARCHAR(50);
    DECLARE name VARCHAR(150);
    DECLARE price DECIMAL(10,2);

    DECLARE cur CURSOR FOR
        SELECT product_id, article, product_name, retail_price FROM `products`;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET done = 1;

    TRUNCATE TABLE `products_bkp`;
    OPEN cur;
    loop1: LOOP
        FETCH cur INTO id, art, name, price;
        IF done THEN LEAVE loop1; END IF;
        INSERT INTO `products_bkp`(product_id, article, product_name, retail_price, bkp_date)
        VALUES (id, art, name, price, NOW());
    END LOOP;
    CLOSE cur;
END$$
DELIMITER ;

-- пустаяс тпблица для бекапа warehouse

DROP TABLE IF EXISTS `warehouse_bkp`;
CREATE TABLE `warehouse_bkp` AS
    SELECT product_id, curr_stock, min_stock FROM `warehouse` WHERE 1=0;
ALTER TABLE `warehouse_bkp` ADD COLUMN bkp_date DATETIME;

-- при вызове построчно копирует в бекап warehouse

DROP PROCEDURE IF EXISTS `bkp_warehouse`;
DELIMITER $$
CREATE PROCEDURE `bkp_warehouse`()
BEGIN
    DECLARE done INT DEFAULT 0;
    DECLARE pid INT;
    DECLARE curr INT;
    DECLARE min  INT;

    DECLARE cur CURSOR FOR
        SELECT product_id, curr_stock, min_stock FROM `warehouse`;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET done = 1;

    TRUNCATE TABLE `warehouse_bkp`;
    OPEN cur;
    loop1: LOOP
        FETCH cur INTO pid, curr, min;
        IF done THEN LEAVE loop1; END IF;
        INSERT INTO `warehouse_bkp`(product_id, curr_stock, min_stock, bkp_date)
        VALUES (pid, curr, min, NOW());
    END LOOP;
    CLOSE cur;
END$$
DELIMITER ;