-- Вариант 23. Выполнять после table.sql и Insert.sql из Lab1.
-- Вся демонстрация проходит внутри транзакции. В конце учебные изменения откатываются.
BEGIN;

-- Проверяем исходный внешний ключ.
SELECT conname, pg_get_constraintdef(oid) AS definition
FROM pg_constraint
WHERE conrelid = 'mail_acceptance'::regclass AND contype = 'f';

-- Временно снимаем внешний ключ, чтобы записать отправление с отсутствующим отделением.
ALTER TABLE mail_acceptance DROP CONSTRAINT fk_mail_post_offices;
INSERT INTO mail_acceptance
    (acceptance_id, office_id, tracking_number, acceptance_datetime, total_cost, is_paid)
VALUES (-1, -1, 'TESTORPHAN23', TIMESTAMP '2026-09-14 15:20', 200, TRUE);

-- Проверяем колонки и ключи схемы в состоянии с нарушением.
SELECT c.table_name, c.column_name, c.data_type,
       EXISTS (
           SELECT 1
           FROM information_schema.key_column_usage AS k
           JOIN information_schema.table_constraints AS t
             ON t.constraint_schema = k.constraint_schema AND t.constraint_name = k.constraint_name
           WHERE t.constraint_type = 'PRIMARY KEY'
             AND k.table_schema = c.table_schema AND k.table_name = c.table_name
             AND k.column_name = c.column_name
       ) AS primary_key,
       EXISTS (
           SELECT 1 FROM pg_constraint
           WHERE conrelid = 'mail_acceptance'::regclass
             AND conname = 'fk_mail_post_offices'
       ) AS office_fk_present
FROM information_schema.columns AS c
WHERE c.table_schema = current_schema()
  AND c.table_name IN ('post_offices', 'mail_acceptance')
ORDER BY c.table_name, c.ordinal_position;

-- 1. Все отделения. Без принятых отправлений поля m.* содержат NULL.
SELECT p.office_id, p.city, p.address, m.tracking_number,
       m.acceptance_datetime, m.dispatch_datetime
FROM Post_offices p
LEFT JOIN Mail_acceptance m ON p.office_id = m.office_id
ORDER BY m.tracking_number IS NULL DESC, p.office_id, m.tracking_number;

-- 2. Все отправления. У отправления без отделения поля p.* содержат NULL.
SELECT p.office_id AS registered_office_id, p.city, p.address,
       m.office_id AS recorded_office_id, m.tracking_number,
       m.acceptance_datetime, m.dispatch_datetime
FROM Post_offices p
RIGHT JOIN Mail_acceptance m ON p.office_id = m.office_id
ORDER BY p.office_id NULLS FIRST, m.tracking_number;

-- Именно RIGHT JOIN с фильтром p.office_id IS NULL выявляет нарушение.
SELECT m.tracking_number, m.office_id AS missing_office_id
FROM post_offices AS p
RIGHT JOIN mail_acceptance AS m ON p.office_id = m.office_id
WHERE p.office_id IS NULL;

-- FULL JOIN показывает обе разновидности несовпадений.
SELECT p.office_id AS registered_office_id, m.office_id AS recorded_office_id, m.tracking_number
FROM post_offices AS p
FULL JOIN mail_acceptance AS m ON p.office_id = m.office_id
WHERE p.office_id IS NULL OR m.acceptance_id IS NULL
ORDER BY p.office_id NULLS FIRST;

-- Удаляем только намеренно добавленную строку и возвращаем проверяемый внешний ключ.
DELETE FROM mail_acceptance WHERE acceptance_id = -1 AND tracking_number = 'TESTORPHAN23';
ALTER TABLE mail_acceptance
    ADD CONSTRAINT fk_mail_post_offices
    FOREIGN KEY (office_id) REFERENCES post_offices (office_id)
    ON UPDATE CASCADE ON DELETE CASCADE;

SELECT conname, convalidated AS validated, pg_get_constraintdef(oid) AS definition
FROM pg_constraint
WHERE conrelid = 'mail_acceptance'::regclass AND contype = 'f';

SELECT m.tracking_number, m.office_id AS missing_office_id
FROM post_offices AS p
RIGHT JOIN mail_acceptance AS m ON p.office_id = m.office_id
WHERE p.office_id IS NULL;

ROLLBACK;
