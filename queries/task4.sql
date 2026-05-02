-- ═══════════════════════════════════════════════════════════════════
-- Задача 4: Оценивание по рубрике (MongoDB)
-- Коннектор: mongodb
-- submission_feedback.rubric — JSON-массив критериев.
-- Парсинг JSON через JSON_PARSE() + UNNEST() + JSON_EXTRACT_SCALAR().
-- ═══════════════════════════════════════════════════════════════════

SELECT
    JSON_EXTRACT_SCALAR(elem, '$.criterion') AS criterion,
    ROUND(AVG(CAST(JSON_EXTRACT_SCALAR(elem, '$.points') AS DOUBLE)), 2) AS avg_points,
    COUNT(*) AS evaluations
FROM mongodb.university.submission_feedback,
     UNNEST(CAST(JSON_PARSE(rubric) AS ARRAY(JSON))) AS t(elem)
GROUP BY JSON_EXTRACT_SCALAR(elem, '$.criterion')
ORDER BY avg_points;
