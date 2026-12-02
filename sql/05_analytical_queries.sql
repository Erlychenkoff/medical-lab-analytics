-- ============================================================================
-- 1. LABORATORY OVERVIEW (Общая статистика лаборатории)
-- ============================================================================

--1. Общая статистика лабораторных исследований
--Сколько всего лабораторных исследований содержится в базе?

SELECT COUNT(*) AS total_lab_events
FROM public.labevents;

-- 2. Сколько уникальных пациентов проходили исследования?

SELECT COUNT(DISTINCT subject_id) AS count_unique_patient
FROM public.labevents ;

--3. Сколько госпитализаций связано с лабораторными исследованиями?

SELECT COUNT(DISTINCT hadm_id) AS count_hadm_with_labevents
FROM public.labevents;

-- ============================================================================
-- 2. LAB TESTS & CATEGORIES (Популярность тестов и категории)
-- ============================================================================

--4. Какие лабораторные исследования встречаются чаще всего?

SELECT dl.label as lab_test, COUNT(l.itemid) AS count_tests
FROM public.labevents l 
JOIN public.d_labitems dl USING (itemid)
GROUP BY dl.label, l.itemid
ORDER BY COUNT(l.itemid) DESC
LIMIT 10;

--5. Какие категории лабораторных исследований представлены в базе?

SELECT DISTINCT INITCAP(category) AS category
FROM public.d_labitems
WHERE itemid IN (
	SELECT DISTINCT itemid
	FROM public.labevents
	)
ORDER BY INITCAP(category);

--6. Анализ лабораторных исследований по типам
--Как распределяется количество исследований по категориям?

SELECT INITCAP(dl.category) as category, COUNT(l.row_id) AS count_tests
FROM public.labevents l 
JOIN public.d_labitems dl USING (itemid)
GROUP BY INITCAP(dl.category)
ORDER BY COUNT(l.row_id) DESC;

-- ============================================================================
-- 3. ADMISSIONS & LAB LOAD (Госпитализации и лабораторная нагрузка)
-- ============================================================================

--7. Сколько лабораторных исследований приходится в среднем на одну госпитализацию?

SELECT ROUND(AVG(cnt), 2)
FROM (
	SELECT COUNT(*) AS cnt
	FROM public.labevents l 
	WHERE hadm_id IS NOT NULL
	GROUP BY hadm_id
	) AS temp

--8. Какие лабораторные исследования чаще всего повторяются в рамках одной госпитализации?

SELECT dl.label, dl.fluid, dl.category,
	SUM(temp.cnt_lab_test) as total_count,
	ROUND(SUM(temp.cnt_lab_test)::NUMERIC / COUNT(temp.hadm_id)::NUMERIC, 2) AS avg_tests_per_admission
FROM (
	SELECT hadm_id, itemid, COUNT(*) AS cnt_lab_test
	FROM public.labevents l
	WHERE hadm_id IS NOT NULL 
	GROUP BY hadm_id, itemid 
	) AS temp
JOIN public.d_labitems AS dl ON temp.itemid = dl.itemid
WHERE dl.label != 'SPECIMEN TYPE'
GROUP BY dl.label, dl.itemid, dl.fluid, dl.category
ORDER BY avg_tests_per_admission DESC 
LIMIT 10;

--9. Какова продолжительность госпитализаций?
--Подсчитываем среднюю, минимальную и максимальную продолжительность пребывания пациента в больнице.

 SELECT ROUND(EXTRACT(EPOCH FROM MIN(a.dischtime - a.admittime))/86400, 2) AS min,
 	ROUND(EXTRACT(EPOCH FROM MAX(a.dischtime - a.admittime))/86400, 2) AS max,
 	ROUND(EXTRACT(EPOCH FROM AVG(a.dischtime - a.admittime))/86400, 2) AS avg
 FROM public.admissions a
 WHERE a.dischtime >= a.admittime;
 
--10. Сколько госпитализаций приходится на одного пациента?

SELECT ROUND(COUNT(DISTINCT a.hadm_id )::NUMERIC / COUNT(DISTINCT a.subject_id), 2) 
	AS avg_hadm_per_subject
FROM public.admissions a ;

--11. Как различается лабораторная нагрузка между госпитализациями?

WITH cnt_temp AS (
	SELECT COUNT(*) AS cnt
	FROM public.labevents l
	WHERE hadm_id IS NOT NULL
	GROUP BY hadm_id
	), 
	
stat_temp AS (
	SELECT COUNT(*) AS total_admissions,
	MIN(cnt) AS min, 
	MAX(cnt) AS max, 
	ROUND(AVG(cnt), 2) AS avg_lab_count,
	PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY cnt) AS median,
	SUM(CASE WHEN cnt <= 50 THEN 1 ELSE 0 END) AS count_1_50,
	SUM(CASE WHEN cnt > 50 AND cnt <= 100 THEN 1 ELSE 0 END) AS count_51_100,
	SUM(CASE WHEN cnt > 100 AND cnt <= 200 THEN 1 ELSE 0 END) AS count_101_200,
	SUM(CASE WHEN cnt > 200 AND cnt <= 500 THEN 1 ELSE 0 END) AS count_201_500,
	SUM(CASE WHEN cnt > 500 THEN 1 ELSE 0 END) AS count_over_500
	FROM cnt_temp
	)
	
SELECT total_admissions, min, max, avg_lab_count, median, count_1_50, count_51_100, count_101_200, count_201_500, count_over_500,
	ROUND((count_1_50::NUMERIC / total_admissions)*100, 2) AS percent_1_50,
	ROUND((count_51_100::NUMERIC / total_admissions)*100, 2) AS percent_51_100,
	ROUND((count_101_200::NUMERIC / total_admissions)*100, 2) AS percent_101_200,
	ROUND((count_201_500::NUMERIC / total_admissions)*100, 2) AS percent_201_500,
	ROUND((count_over_500::NUMERIC / total_admissions)*100, 2) AS percent_over_500
FROM stat_temp;

-- ============================================================================
-- 4. PATIENT DEMOGRAPHICS (Демография пациентов)
-- ============================================================================

--12. Как распределяются пациенты по полу?

WITH temp AS (
	SELECT COUNT(*) AS total,
	SUM (CASE 
		WHEN gender = 'M' THEN 1 ELSE 0
	END
	) AS man_count,
	SUM (CASE 
		WHEN gender = 'F' THEN 1 ELSE 0
	END
	) AS woman_count
	FROM public.patients p
	)

SELECT man_count, 
	woman_count,
	ROUND(man_count::NUMERIC / total * 100, 2) AS man_percent,
	ROUND(woman_count::NUMERIC / total * 100, 2) AS woman_percent
FROM temp

--13. Каково возрастное распределение пациентов?
--Возраст определяется на момент первой госпитализации.

WITH temp AS (
	SELECT a.subject_id, MIN(a.admittime) AS first_date
	FROM public.admissions a 
	GROUP BY a.subject_id 
),

age_tab AS (SELECT SUM(CASE 
		WHEN EXTRACT(YEAR FROM AGE(t.first_date, p.dob)) = 0 THEN 1 ELSE 0
	END) AS "Under 1 year",
	SUM(CASE 
		WHEN EXTRACT(YEAR FROM AGE(t.first_date, p.dob)) >= 90 THEN 1 ELSE 0
	END) AS "Masked age (90+)",
	SUM(CASE 
		WHEN EXTRACT(YEAR FROM AGE(t.first_date, p.dob)) BETWEEN 1 AND 17 THEN 1 ELSE 0
	END) AS "Age 1-17",
	SUM(CASE 
		WHEN EXTRACT(YEAR FROM AGE(t.first_date, p.dob)) BETWEEN 18 AND 29 THEN 1 ELSE 0
	END) AS "Age 18-29",
	SUM(CASE 
		WHEN EXTRACT(YEAR FROM AGE(t.first_date, p.dob)) BETWEEN 30 AND 44 THEN 1 ELSE 0
	END) AS "Age 30-44",
	SUM(CASE 
		WHEN EXTRACT(YEAR FROM AGE(t.first_date, p.dob)) BETWEEN 45 AND 59 THEN 1 ELSE 0
	END) AS "Age 45-59",
	SUM(CASE 
		WHEN EXTRACT(YEAR FROM AGE(t.first_date, p.dob)) BETWEEN 60 AND 74 THEN 1 ELSE 0
	END) AS "Age 60-74",
	SUM(CASE 
		WHEN EXTRACT(YEAR FROM AGE(t.first_date, p.dob)) BETWEEN 75 AND 89 THEN 1 ELSE 0
	END) AS "Age 75-89",
	COUNT(*) AS total
FROM public.patients p
JOIN temp t ON t.subject_id = p.subject_id
)

SELECT "Under 1 year", "Age 1-17", "Age 18-29", "Age 30-44", "Age 45-59", "Age 60-74", "Age 75-89",
"Masked age (90+)",
ROUND("Under 1 year"::NUMERIC / total * 100, 2) AS "% Under 1 year",
ROUND("Age 1-17"::NUMERIC / total * 100, 2) AS "% Age 1-17",
ROUND("Age 18-29"::NUMERIC / total * 100, 2) AS "% Age 18-29",
ROUND("Age 30-44"::NUMERIC / total * 100, 2) AS "% Age 30-44",
ROUND("Age 45-59"::NUMERIC / total * 100, 2) AS "% Age 45-59",
ROUND("Age 60-74"::NUMERIC / total * 100, 2) AS "% Age 60-74",
ROUND("Age 75-89"::NUMERIC / total * 100, 2) AS "% Age 75-89",
ROUND("Masked age (90+)"::NUMERIC / total * 100, 2) AS "% Masked age (90+)"
FROM age_tab

-- ============================================================================
-- 5. HOSPITAL MORTALITY (Госпитальная летальность)
-- ============================================================================

/* 14. Госпитальная летальность
- Общее количество госпитализаций.
- Количество госпитализаций с летальным исходом.
- Доля летальных исходов. */

SELECT COUNT(DISTINCT hadm_id) AS total_adm,
	(SELECT COUNT(DISTINCT hadm_id) AS letal_adm
	FROM public.admissions a 
	WHERE a.hospital_expire_flag = 1) AS hospital_mortality,
	ROUND((SELECT COUNT(DISTINCT hadm_id) AS letal_adm
	FROM public.admissions a 
	WHERE a.hospital_expire_flag = 1)::NUMERIC / COUNT(DISTINCT hadm_id) * 100, 2) AS "% hospital mortality"
FROM public.admissions a 

/* 15. Летальность в разных возрастных группах
- Сравним долю летальных исходов в возрастных группах.
- Возраст будем определять на момент поступления.
- Пациентов с замаскированным возрастом выделим отдельно. */

WITH total AS (SELECT SUM(CASE 
		WHEN EXTRACT(YEAR FROM AGE(a.admittime, p.dob)) = 0 THEN 1 ELSE 0
	END) AS "Under 1 year",
	SUM(CASE 
		WHEN EXTRACT(YEAR FROM AGE(a.admittime, p.dob)) >= 90 THEN 1 ELSE 0
	END) AS "Masked age (90+)",
	SUM(CASE 
		WHEN EXTRACT(YEAR FROM AGE(a.admittime, p.dob)) BETWEEN 1 AND 17 THEN 1 ELSE 0
	END) AS "Age 1-17",
	SUM(CASE 
		WHEN EXTRACT(YEAR FROM AGE(a.admittime, p.dob)) BETWEEN 18 AND 29 THEN 1 ELSE 0
	END) AS "Age 18-29",
	SUM(CASE 
		WHEN EXTRACT(YEAR FROM AGE(a.admittime, p.dob)) BETWEEN 30 AND 44 THEN 1 ELSE 0
	END) AS "Age 30-44",
	SUM(CASE 
		WHEN EXTRACT(YEAR FROM AGE(a.admittime, p.dob)) BETWEEN 45 AND 59 THEN 1 ELSE 0
	END) AS "Age 45-59",
	SUM(CASE 
		WHEN EXTRACT(YEAR FROM AGE(a.admittime, p.dob)) BETWEEN 60 AND 74 THEN 1 ELSE 0
	END) AS "Age 60-74",
	SUM(CASE 
		WHEN EXTRACT(YEAR FROM AGE(a.admittime, p.dob)) BETWEEN 75 AND 89 THEN 1 ELSE 0
	END) AS "Age 75-89"
FROM public.patients p
JOIN public.admissions a ON a.subject_id = p.subject_id),


mortal AS (SELECT SUM(CASE 
		WHEN EXTRACT(YEAR FROM AGE(a.admittime, p.dob)) = 0 THEN 1 ELSE 0
	END) AS "Under 1 year",
	SUM(CASE 
		WHEN EXTRACT(YEAR FROM AGE(a.admittime, p.dob)) >= 90 THEN 1 ELSE 0
	END) AS "Masked age (90+)",
	SUM(CASE 
		WHEN EXTRACT(YEAR FROM AGE(a.admittime, p.dob)) BETWEEN 1 AND 17 THEN 1 ELSE 0
	END) AS "Age 1-17",
	SUM(CASE 
		WHEN EXTRACT(YEAR FROM AGE(a.admittime, p.dob)) BETWEEN 18 AND 29 THEN 1 ELSE 0
	END) AS "Age 18-29",
	SUM(CASE 
		WHEN EXTRACT(YEAR FROM AGE(a.admittime, p.dob)) BETWEEN 30 AND 44 THEN 1 ELSE 0
	END) AS "Age 30-44",
	SUM(CASE 
		WHEN EXTRACT(YEAR FROM AGE(a.admittime, p.dob)) BETWEEN 45 AND 59 THEN 1 ELSE 0
	END) AS "Age 45-59",
	SUM(CASE 
		WHEN EXTRACT(YEAR FROM AGE(a.admittime, p.dob)) BETWEEN 60 AND 74 THEN 1 ELSE 0
	END) AS "Age 60-74",
	SUM(CASE 
		WHEN EXTRACT(YEAR FROM AGE(a.admittime, p.dob)) BETWEEN 75 AND 89 THEN 1 ELSE 0
	END) AS "Age 75-89"
FROM public.patients p
JOIN public.admissions a ON a.subject_id = p.subject_id
WHERE a.hospital_expire_flag = 1)

SELECT ROUND(m."Under 1 year"::NUMERIC / t."Under 1 year" * 100, 2) AS "Under 1 year",
	ROUND(m."Age 1-17"::NUMERIC / t."Age 1-17" * 100, 2) AS "Age 1-17",
	ROUND(m."Age 18-29"::NUMERIC / t."Age 18-29" * 100, 2) AS "Age 18-29",
	ROUND(m."Age 30-44"::NUMERIC / t."Age 30-44" * 100, 2) AS "Age 30-44",
	ROUND(m."Age 45-59"::NUMERIC / t."Age 45-59" * 100, 2) AS "Age 45-59",
	ROUND(m."Age 60-74"::NUMERIC / t."Age 60-74" * 100, 2) AS "Age 60-74",
	ROUND(m."Age 75-89"::NUMERIC / t."Age 75-89" * 100, 2) AS "Age 75-89",
	ROUND(m."Masked age (90+)"::NUMERIC / t."Masked age (90+)" * 100, 2) AS "Masked age (90+)"
FROM total t
CROSS JOIN mortal m

















