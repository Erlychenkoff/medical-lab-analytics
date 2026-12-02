-- ============================================================================
-- 1. СОЗДАНИЕ СХЕМЫ И STAGING-ТАБЛИЦ
-- ============================================================================
-- Все поля имеют тип TEXT.
-- На этапе загрузки сохраняем исходные значения без преобразования типов.


CREATE SCHEMA IF NOT EXISTS staging;


-- 1.1. PATIENTS

CREATE TABLE IF NOT EXISTS staging.patients (
    row_id TEXT,
    subject_id TEXT,
    gender TEXT,
    dob TEXT,
    dod TEXT,
    dod_hosp TEXT,
    dod_ssn TEXT,
    expire_flag TEXT
);


-- 1.2. ADMISSIONS

CREATE TABLE IF NOT EXISTS staging.admissions (
    row_id TEXT,
    subject_id TEXT,
    hadm_id TEXT,
    admittime TEXT,
    dischtime TEXT,
    deathtime TEXT,
    admission_type TEXT,
    admission_location TEXT,
    discharge_location TEXT,
    insurance TEXT,
    language TEXT,
    religion TEXT,
    marital_status TEXT,
    ethnicity TEXT,
    edregtime TEXT,
    edouttime TEXT,
    diagnosis TEXT,
    hospital_expire_flag TEXT,
    has_chartevents_data TEXT
);


-- 1.3. D_LABITEMS

CREATE TABLE IF NOT EXISTS staging.d_labitems (
    row_id TEXT,
    itemid TEXT,
    label TEXT,
    fluid TEXT,
    category TEXT,
    loinc_code TEXT
);


-- 1.4. LABEVENTS

CREATE TABLE IF NOT EXISTS staging.labevents (
    row_id TEXT,
    subject_id TEXT,
    hadm_id TEXT,
    itemid TEXT,
    charttime TEXT,
    value TEXT,
    valuenum TEXT,
    valueuom TEXT,
    flag TEXT
);



-- ============================================================================
-- 2. ОЧИСТКА STAGING ПЕРЕД ИМПОРТОМ CSV
-- ============================================================================
-- ВНИМАНИЕ:
-- Этот блок запускается ОТДЕЛЬНО перед импортом CSV.
-- Не запускай его повторно после загрузки файлов!


TRUNCATE TABLE
    staging.labevents,
    staging.admissions,
    staging.patients,
    staging.d_labitems;


-- ============================================================================
-- 3. ИМПОРТ CSV В STAGING
-- ============================================================================
-- Выполняется через DBeaver (Import Data).
--
-- PATIENTS.csv   -> staging.patients
-- ADMISSIONS.csv -> staging.admissions
-- D_LABITEMS.csv -> staging.d_labitems
-- LABEVENTS.csv  -> staging.labevents
--
-- После импорта всех четырёх файлов переходить к разделу 4.



-- ============================================================================
-- 4. ПРЕДВАРИТЕЛЬНАЯ ПРОВЕРКА STAGING
-- ============================================================================


-- 4.1. Количество загруженных строк

SELECT
    'patients' AS table_name,
    COUNT(*) AS total_rows
FROM staging.patients

UNION ALL

SELECT
    'admissions',
    COUNT(*)
FROM staging.admissions

UNION ALL

SELECT
    'd_labitems',
    COUNT(*)
FROM staging.d_labitems

UNION ALL

SELECT
    'labevents',
    COUNT(*)
FROM staging.labevents;


-- 4.2. Проверка дубликатов row_id в PATIENTS

SELECT
    row_id,
    COUNT(*) AS duplicate_count
FROM staging.patients
WHERE NULLIF(btrim(row_id), '') IS NOT NULL
GROUP BY row_id
HAVING COUNT(*) > 1
ORDER BY duplicate_count DESC;


-- 4.3. Проверка дубликатов row_id в ADMISSIONS

SELECT
    row_id,
    COUNT(*) AS duplicate_count
FROM staging.admissions
WHERE NULLIF(btrim(row_id), '') IS NOT NULL
GROUP BY row_id
HAVING COUNT(*) > 1
ORDER BY duplicate_count DESC;


-- 4.4. Проверка дубликатов row_id в D_LABITEMS

SELECT
    row_id,
    COUNT(*) AS duplicate_count
FROM staging.d_labitems
WHERE NULLIF(btrim(row_id), '') IS NOT NULL
GROUP BY row_id
HAVING COUNT(*) > 1
ORDER BY duplicate_count DESC;


-- 4.5. Проверка дубликатов row_id в LABEVENTS

SELECT
    row_id,
    COUNT(*) AS duplicate_count
FROM staging.labevents
WHERE NULLIF(btrim(row_id), '') IS NOT NULL
GROUP BY row_id
HAVING COUNT(*) > 1
ORDER BY duplicate_count DESC;


-- 4.6. Проверка незаполненных row_id в LABEVENTS

SELECT
    COUNT(*) AS total_rows,
    COUNT(NULLIF(btrim(row_id), '')) AS not_null_row_id,
    COUNT(*) - COUNT(NULLIF(btrim(row_id), '')) AS null_row_id
FROM staging.labevents;



-- ============================================================================
-- 5. ПЕРЕНОС ДАННЫХ ИЗ STAGING В PUBLIC
-- ============================================================================
-- Перед запуском убедись, что все четыре CSV импортированы.
--
-- TRUNCATE и INSERT выполняются в одной транзакции.
-- При ошибке можно отменить изменения через ROLLBACK.


BEGIN;


-- 5.1. ОЧИСТКА ЦЕЛЕВЫХ ТАБЛИЦ

-- Все связанные таблицы перечислены в одной команде TRUNCATE.
-- Это позволяет очистить их при наличии внешних ключей между ними.

TRUNCATE TABLE
    public.labevents,
    public.admissions,
    public.patients,
    public.d_labitems;


-- 5.2. D_LABITEMS

INSERT INTO public.d_labitems (
    row_id,
    itemid,
    label,
    fluid,
    category,
    loinc_code
)
SELECT
    NULLIF(btrim(s.row_id), '')::INT,
    NULLIF(btrim(s.itemid), '')::INT,
    NULLIF(btrim(s.label), ''),
    NULLIF(btrim(s.fluid), ''),
    NULLIF(btrim(s.category), ''),
    NULLIF(btrim(s.loinc_code), '')
FROM staging.d_labitems AS s;


-- 5.3. PATIENTS

INSERT INTO public.patients (
    row_id,
    subject_id,
    gender,
    dob,
    dod,
    dod_hosp,
    dod_ssn,
    expire_flag
)
SELECT
    NULLIF(btrim(s.row_id), '')::INT,
    NULLIF(btrim(s.subject_id), '')::INT,
    NULLIF(btrim(s.gender), ''),
    NULLIF(btrim(s.dob), '')::TIMESTAMP,
    NULLIF(btrim(s.dod), '')::TIMESTAMP,
    NULLIF(btrim(s.dod_hosp), '')::TIMESTAMP,
    NULLIF(btrim(s.dod_ssn), '')::TIMESTAMP,
    NULLIF(btrim(s.expire_flag), '')::INT
FROM staging.patients AS s;


-- 5.4. ADMISSIONS

INSERT INTO public.admissions (
    row_id,
    subject_id,
    hadm_id,
    admittime,
    dischtime,
    deathtime,
    admission_type,
    admission_location,
    discharge_location,
    insurance,
    language,
    religion,
    marital_status,
    ethnicity,
    edregtime,
    edouttime,
    diagnosis,
    hospital_expire_flag,
    has_chartevents_data
)
SELECT
    NULLIF(btrim(s.row_id), '')::INT,
    NULLIF(btrim(s.subject_id), '')::INT,
    NULLIF(btrim(s.hadm_id), '')::INT,
    NULLIF(btrim(s.admittime), '')::TIMESTAMP,
    NULLIF(btrim(s.dischtime), '')::TIMESTAMP,
    NULLIF(btrim(s.deathtime), '')::TIMESTAMP,
    NULLIF(btrim(s.admission_type), '')::VARCHAR(50),
    NULLIF(btrim(s.admission_location), '')::VARCHAR(100),
    NULLIF(btrim(s.discharge_location), '')::VARCHAR(100),
    NULLIF(btrim(s.insurance), '')::VARCHAR(50),
    NULLIF(btrim(s.language), '')::VARCHAR(20),
    NULLIF(btrim(s.religion), '')::VARCHAR(50),
    NULLIF(btrim(s.marital_status), '')::VARCHAR(50),
    NULLIF(btrim(s.ethnicity), '')::VARCHAR(100),
    NULLIF(btrim(s.edregtime), '')::TIMESTAMP,
    NULLIF(btrim(s.edouttime), '')::TIMESTAMP,
    NULLIF(btrim(s.diagnosis), ''),
    NULLIF(btrim(s.hospital_expire_flag), '')::INT,
    NULLIF(btrim(s.has_chartevents_data), '')::INT
FROM staging.admissions AS s;


-- 5.5. LABEVENTS

INSERT INTO public.labevents (
    row_id,
    subject_id,
    hadm_id,
    itemid,
    charttime,
    value,
    valuenum,
    valueuom,
    flag
)
SELECT
    NULLIF(btrim(s.row_id), '')::INT,
    NULLIF(btrim(s.subject_id), '')::INT,
    NULLIF(btrim(s.hadm_id), '')::INT,
    NULLIF(btrim(s.itemid), '')::INT,
    NULLIF(btrim(s.charttime), '')::TIMESTAMP,
    NULLIF(btrim(s.value), ''),
    NULLIF(btrim(s.valuenum), '')::DOUBLE PRECISION,
    NULLIF(btrim(s.valueuom), ''),
    NULLIF(btrim(s.flag), '')
FROM staging.labevents AS s;


-- Если все INSERT прошли успешно:

COMMIT;

-- Если произошла ошибка до COMMIT:
-- Выполнить ROLLBACK;



-- ============================================================================
-- 6. КОНТРОЛЬ КОЛИЧЕСТВА СТРОК: STAGING VS PUBLIC
-- ============================================================================
-- Количество строк в каждой паре таблиц должно совпадать.


SELECT
    'patients' AS table_name,
    (SELECT COUNT(*) FROM staging.patients) AS staging_rows,
    (SELECT COUNT(*) FROM public.patients) AS public_rows

UNION ALL

SELECT
    'admissions',
    (SELECT COUNT(*) FROM staging.admissions),
    (SELECT COUNT(*) FROM public.admissions)

UNION ALL

SELECT
    'd_labitems',
    (SELECT COUNT(*) FROM staging.d_labitems),
    (SELECT COUNT(*) FROM public.d_labitems)

UNION ALL

SELECT
    'labevents',
    (SELECT COUNT(*) FROM staging.labevents),
    (SELECT COUNT(*) FROM public.labevents);



-- ============================================================================
-- 7. ПРОВЕРКА ЗАПОЛНЕННОСТИ КЛЮЧЕВЫХ ПОЛЕЙ LABEVENTS
-- ============================================================================


SELECT
    COUNT(*) AS total_rows,
    COUNT(row_id) AS not_null_row_id,
    COUNT(subject_id) AS not_null_subject_id,
    COUNT(hadm_id) AS not_null_hadm_id,
    COUNT(itemid) AS not_null_itemid,
    COUNT(charttime) AS not_null_charttime,
    COUNT(valuenum) AS not_null_valuenum
FROM public.labevents;



-- ============================================================================
-- 8. ФИНАЛЬНАЯ ПРОВЕРКА ДУБЛИКАТОВ В PUBLIC.LABEVENTS
-- ============================================================================
-- При отсутствии дубликатов запрос вернёт пустой результат.


SELECT
    row_id,
    COUNT(*) AS duplicate_count
FROM public.labevents
GROUP BY row_id
HAVING COUNT(*) > 1
ORDER BY duplicate_count DESC;