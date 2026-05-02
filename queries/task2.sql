-- ═══════════════════════════════════════════════════════════════════
-- Задача 2: Пунктуальность сдач (PostgreSQL)
-- Коннектор: postgres
-- JOIN submissions <-> assignments: delay_days = submitted_ts > due_dt.
-- Доля просрочек по курсам.
-- ═══════════════════════════════════════════════════════════════════

SELECT
    a.course_id,
    ROUND(
        COUNT(*) FILTER (WHERE s.submitted_ts > a.due_dt) * 100.0 / COUNT(*),
        2
    ) AS late_pct,
    COUNT(*) AS total
FROM postgres.public.submissions s
JOIN postgres.public.assignments a ON s.assignment_id = a.assignment_id
GROUP BY a.course_id
ORDER BY late_pct DESC;
