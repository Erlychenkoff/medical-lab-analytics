--создание индексов

CREATE INDEX labevents_subject_id_idx ON public.labevents (subject_id);
CREATE INDEX labevents_hadm_id_idx ON public.labevents (hadm_id);
CREATE INDEX labevents_itemid_idx ON public.labevents (itemid);
CREATE INDEX labevents_charttime_idx ON public.labevents (charttime);
CREATE INDEX admissions_subject_id_idx ON public.admissions (subject_id);

--проверка работы индексов

EXPLAIN ANALYZE
SELECT p.subject_id, p.gender, l.itemid, l.charttime, l.value, l.valuenum, l.valueuom
FROM public.patients p
JOIN public.labevents l ON p.subject_id = l.subject_id
WHERE p.subject_id = 33
ORDER BY charttime;