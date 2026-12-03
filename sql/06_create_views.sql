-- ============================================================================
-- VIEWS FOR POWER BI: MIMIC DATASET
-- PostgreSQL
-- ============================================================================


-- ============================================================================
-- 1. KPI-СВОДКА ПО АНАЛИЗАМ, ГОСПИТАЛИЗАЦИЯМ И ЛЕТАЛЬНОСТИ
-- (запросы 1, 2, 3, 7, 10, 14)
-- ============================================================================

CREATE OR REPLACE VIEW public.v_kpi_summary AS
WITH lab_per_hadm AS (
    SELECT
        hadm_id,
        COUNT(*) AS lab_cnt
    FROM public.labevents
    WHERE hadm_id IS NOT NULL
    GROUP BY hadm_id
),
lab_avg_per_hadm AS (
    SELECT
        ROUND(AVG(lab_cnt)::NUMERIC, 2) AS avg_lab_events_per_admission
    FROM lab_per_hadm
),
adm_stats AS (
    SELECT
        COUNT(DISTINCT hadm_id) AS total_admissions,
        COUNT(DISTINCT hadm_id) FILTER (WHERE hospital_expire_flag = 1) AS fatal_admissions,
        COUNT(DISTINCT subject_id) AS admission_patients
    FROM public.admissions
),
lab_stats AS (
    SELECT
        COUNT(*) AS total_lab_events,
        COUNT(DISTINCT subject_id) AS unique_lab_patients,
        COUNT(DISTINCT hadm_id) AS hadm_with_labevents
    FROM public.labevents
)
SELECT
    l.total_lab_events,
    l.unique_lab_patients,
    l.hadm_with_labevents,
    a.total_admissions,
    a.fatal_admissions,
    ROUND(
        a.fatal_admissions::NUMERIC / NULLIF(a.total_admissions, 0) * 100,
        2
    ) AS hospital_mortality_pct,
    ROUND(
        a.total_admissions::NUMERIC / NULLIF(a.admission_patients, 0),
        2
    ) AS avg_admissions_per_patient,
    avg_h.avg_lab_events_per_admission
FROM lab_stats l
CROSS JOIN adm_stats a
CROSS JOIN lab_avg_per_hadm avg_h;


-- ============================================================================
-- 2. ТОП ЛАБОРАТОРНЫХ ИССЛЕДОВАНИЙ (ЗАПРОС 4)
-- ============================================================================

CREATE OR REPLACE VIEW public.v_top_lab_tests AS
SELECT
    l.itemid,
    dl.label AS lab_test,
    INITCAP(dl.category) AS category,
    dl.fluid,
    COUNT(l.itemid) AS count_tests
FROM public.labevents l
JOIN public.d_labitems dl
    ON l.itemid = dl.itemid
GROUP BY
    l.itemid,
    dl.label,
    dl.category,
    dl.fluid;


-- ============================================================================
-- 3. РАСПРЕДЕЛЕНИЕ АНАЛИЗОВ ПО КАТЕГОРИЯМ (ЗАПРОСЫ 5, 6)
-- ============================================================================

CREATE OR REPLACE VIEW public.v_lab_tests_by_category AS
SELECT
    COALESCE(INITCAP(NULLIF(btrim(dl.category), '')), 'Unknown') AS category,
    COUNT(l.row_id) AS count_tests,
    COUNT(DISTINCT l.itemid) AS unique_items_cnt,
    COUNT(DISTINCT l.subject_id) AS unique_patients_cnt
FROM public.labevents l
JOIN public.d_labitems dl
    ON l.itemid = dl.itemid
GROUP BY
    COALESCE(INITCAP(NULLIF(btrim(dl.category), '')), 'Unknown');


-- ============================================================================
-- 4. ПОВТОРЯЕМОСТЬ АНАЛИЗОВ В РАМКАХ ГОСПИТАЛИЗАЦИИ (ЗАПРОС 8)
-- ============================================================================

CREATE OR REPLACE VIEW public.v_lab_repeat_frequency AS
WITH per_hadm_test AS (
    SELECT
        hadm_id,
        itemid,
        COUNT(*) AS cnt_lab_test
    FROM public.labevents
    WHERE hadm_id IS NOT NULL
    GROUP BY
        hadm_id,
        itemid
)
SELECT
    dl.itemid,
    dl.label,
    dl.fluid,
    INITCAP(dl.category) AS category,
    SUM(t.cnt_lab_test) AS total_count,
    COUNT(t.hadm_id) AS admissions_cnt,
    ROUND(
        SUM(t.cnt_lab_test)::NUMERIC / NULLIF(COUNT(t.hadm_id), 0)::NUMERIC,
        2
    ) AS test_freq
FROM per_hadm_test t
JOIN public.d_labitems dl
    ON t.itemid = dl.itemid
WHERE dl.label IS DISTINCT FROM 'SPECIMEN TYPE'
GROUP BY
    dl.itemid,
    dl.label,
    dl.fluid,
    dl.category;


-- ============================================================================
-- 5. ПРОДОЛЖИТЕЛЬНОСТЬ ГОСПИТАЛИЗАЦИЙ (ЗАПРОС 9)
-- ============================================================================

CREATE OR REPLACE VIEW public.v_admission_duration AS
SELECT
    ROUND((EXTRACT(EPOCH FROM MIN(dischtime - admittime)) / 86400)::NUMERIC, 2) AS min_days,
    ROUND((EXTRACT(EPOCH FROM MAX(dischtime - admittime)) / 86400)::NUMERIC, 2) AS max_days,
    ROUND((EXTRACT(EPOCH FROM AVG(dischtime - admittime)) / 86400)::NUMERIC, 2) AS avg_days
FROM public.admissions
WHERE dischtime IS NOT NULL
  AND admittime IS NOT NULL
  AND dischtime >= admittime;


-- ============================================================================
-- 6. ЛАБОРАТОРНАЯ НАГРУЗКА ПО ГОСПИТАЛИЗАЦИЯМ (ЗАПРОС 11)
-- ============================================================================

CREATE OR REPLACE VIEW public.v_lab_workload_buckets AS
WITH cnt_per_hadm AS (
    SELECT
        hadm_id,
        COUNT(*) AS lab_cnt
    FROM public.labevents
    WHERE hadm_id IS NOT NULL
    GROUP BY hadm_id
),
bucketed AS (
    SELECT
        hadm_id,
        lab_cnt,
        CASE
            WHEN lab_cnt <= 50 THEN '1-50'
            WHEN lab_cnt <= 100 THEN '51-100'
            WHEN lab_cnt <= 200 THEN '101-200'
            WHEN lab_cnt <= 500 THEN '201-500'
            ELSE '500+'
        END AS workload_bucket,
        CASE
            WHEN lab_cnt <= 50 THEN 1
            WHEN lab_cnt <= 100 THEN 2
            WHEN lab_cnt <= 200 THEN 3
            WHEN lab_cnt <= 500 THEN 4
            ELSE 5
        END AS bucket_order
    FROM cnt_per_hadm
)
SELECT
    workload_bucket,
    bucket_order,
    COUNT(*) AS admissions_cnt,
    ROUND(
        COUNT(*)::NUMERIC / NULLIF(SUM(COUNT(*)) OVER (), 0) * 100,
        2
    ) AS admissions_pct,
    MIN(lab_cnt) AS min_labs_in_bucket,
    MAX(lab_cnt) AS max_labs_in_bucket,
    ROUND(AVG(lab_cnt)::NUMERIC, 2) AS avg_labs_in_bucket
FROM bucketed
GROUP BY
    workload_bucket,
    bucket_order;


-- ============================================================================
-- 7. РАСПРЕДЕЛЕНИЕ ПАЦИЕНТОВ ПО ПОЛУ (ЗАПРОС 12)
-- ============================================================================

CREATE OR REPLACE VIEW public.v_patients_by_gender AS
SELECT
    COALESCE(NULLIF(btrim(gender), ''), 'Unknown') AS gender,
    COUNT(*) AS patients_cnt,
    ROUND(
        COUNT(*)::NUMERIC / NULLIF(SUM(COUNT(*)) OVER (), 0) * 100,
        2
    ) AS patients_pct
FROM public.patients
GROUP BY
    COALESCE(NULLIF(btrim(gender), ''), 'Unknown');


-- ============================================================================
-- 8. ВОЗРАСТНОЕ РАСПРЕДЕЛЕНИЕ И ЛЕТАЛЬНОСТЬ ПО ВОЗРАСТАМ (ЗАПРОСЫ 13, 15)
-- ============================================================================

CREATE OR REPLACE VIEW public.v_age_groups_mortality AS
WITH first_adm AS (
    SELECT
        subject_id,
        MIN(admittime) AS first_admittime
    FROM public.admissions
    WHERE admittime IS NOT NULL
    GROUP BY subject_id
),
patient_ages AS (
    SELECT
        p.subject_id,
        CASE
            WHEN EXTRACT(YEAR FROM AGE(f.first_admittime, p.dob)) = 0 THEN 'Under 1 year'
            WHEN EXTRACT(YEAR FROM AGE(f.first_admittime, p.dob)) >= 90 THEN 'Masked age (90+)'
            WHEN EXTRACT(YEAR FROM AGE(f.first_admittime, p.dob)) BETWEEN 1 AND 17 THEN 'Age 1-17'
            WHEN EXTRACT(YEAR FROM AGE(f.first_admittime, p.dob)) BETWEEN 18 AND 29 THEN 'Age 18-29'
            WHEN EXTRACT(YEAR FROM AGE(f.first_admittime, p.dob)) BETWEEN 30 AND 44 THEN 'Age 30-44'
            WHEN EXTRACT(YEAR FROM AGE(f.first_admittime, p.dob)) BETWEEN 45 AND 59 THEN 'Age 45-59'
            WHEN EXTRACT(YEAR FROM AGE(f.first_admittime, p.dob)) BETWEEN 60 AND 74 THEN 'Age 60-74'
            WHEN EXTRACT(YEAR FROM AGE(f.first_admittime, p.dob)) BETWEEN 75 AND 89 THEN 'Age 75-89'
            ELSE 'Unknown'
        END AS age_group,
        CASE
            WHEN EXTRACT(YEAR FROM AGE(f.first_admittime, p.dob)) = 0 THEN 1
            WHEN EXTRACT(YEAR FROM AGE(f.first_admittime, p.dob)) BETWEEN 1 AND 17 THEN 2
            WHEN EXTRACT(YEAR FROM AGE(f.first_admittime, p.dob)) BETWEEN 18 AND 29 THEN 3
            WHEN EXTRACT(YEAR FROM AGE(f.first_admittime, p.dob)) BETWEEN 30 AND 44 THEN 4
            WHEN EXTRACT(YEAR FROM AGE(f.first_admittime, p.dob)) BETWEEN 45 AND 59 THEN 5
            WHEN EXTRACT(YEAR FROM AGE(f.first_admittime, p.dob)) BETWEEN 60 AND 74 THEN 6
            WHEN EXTRACT(YEAR FROM AGE(f.first_admittime, p.dob)) BETWEEN 75 AND 89 THEN 7
            WHEN EXTRACT(YEAR FROM AGE(f.first_admittime, p.dob)) >= 90 THEN 8
            ELSE 9
        END AS age_order
    FROM public.patients p
    JOIN first_adm f
        ON p.subject_id = f.subject_id
    WHERE p.dob IS NOT NULL
),
adm_age_mortality AS (
    SELECT
        a.hadm_id,
        a.hospital_expire_flag,
        CASE
            WHEN EXTRACT(YEAR FROM AGE(a.admittime, p.dob)) = 0 THEN 'Under 1 year'
            WHEN EXTRACT(YEAR FROM AGE(a.admittime, p.dob)) >= 90 THEN 'Masked age (90+)'
            WHEN EXTRACT(YEAR FROM AGE(a.admittime, p.dob)) BETWEEN 1 AND 17 THEN 'Age 1-17'
            WHEN EXTRACT(YEAR FROM AGE(a.admittime, p.dob)) BETWEEN 18 AND 29 THEN 'Age 18-29'
            WHEN EXTRACT(YEAR FROM AGE(a.admittime, p.dob)) BETWEEN 30 AND 44 THEN 'Age 30-44'
            WHEN EXTRACT(YEAR FROM AGE(a.admittime, p.dob)) BETWEEN 45 AND 59 THEN 'Age 45-59'
            WHEN EXTRACT(YEAR FROM AGE(a.admittime, p.dob)) BETWEEN 60 AND 74 THEN 'Age 60-74'
            WHEN EXTRACT(YEAR FROM AGE(a.admittime, p.dob)) BETWEEN 75 AND 89 THEN 'Age 75-89'
            ELSE 'Unknown'
        END AS age_group
    FROM public.admissions a
    JOIN public.patients p
        ON a.subject_id = p.subject_id
    WHERE a.admittime IS NOT NULL
      AND p.dob IS NOT NULL
),
mort_by_group AS (
    SELECT
        age_group,
        COUNT(*) AS total_admissions_in_age,
        COUNT(*) FILTER (WHERE hospital_expire_flag = 1) AS fatal_admissions_in_age
    FROM adm_age_mortality
    GROUP BY age_group
)
SELECT
    pa.age_group,
    pa.age_order,
    COUNT(*) AS unique_patients_cnt,
    ROUND(
        COUNT(*)::NUMERIC / NULLIF(SUM(COUNT(*)) OVER (), 0) * 100,
        2
    ) AS patients_pct,
    COALESCE(m.total_admissions_in_age, 0) AS total_admissions_in_age,
    COALESCE(m.fatal_admissions_in_age, 0) AS fatal_admissions_in_age,
    ROUND(
        COALESCE(m.fatal_admissions_in_age, 0)::NUMERIC
        / NULLIF(m.total_admissions_in_age, 0) * 100,
        2
    ) AS mortality_rate_pct
FROM patient_ages pa
LEFT JOIN mort_by_group m
    ON pa.age_group = m.age_group
GROUP BY
    pa.age_group,
    pa.age_order,
    m.total_admissions_in_age,
    m.fatal_admissions_in_age;