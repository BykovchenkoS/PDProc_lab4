-- ═══════════════════════════════════════════════════════════════════
-- Задача 3: Распределение оценок (PostgreSQL)
-- Коннектор: postgres
-- По каждому заданию: средняя оценка, медиана, доля нулей.
-- ═══════════════════════════════════════════════════════════════════

SELECT
    a.assignment_id,
    a.course_id,
    ROUND(AVG(s.score), 2) AS avg_score,
    CAST(APPROX_PERCENTILE(CAST(s.score AS DOUBLE), 0.5) AS INT) AS median,
    ROUND(COUNT(*) FILTER (WHERE s.score = 0) * 100.0 / COUNT(*), 2) AS zero_pct,
    COUNT(*) AS total
FROM postgres.public.submissions s
JOIN postgres.public.assignments a ON s.assignment_id = a.assignment_id
GROUP BY a.assignment_id, a.course_id
ORDER BY avg_score;
