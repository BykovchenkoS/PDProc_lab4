-- ═══════════════════════════════════════════════════════════════════
-- Задача 1: Нагрузка курсов (PostgreSQL)
-- Коннектор: postgres
-- Для каждого course_id: число студентов и число заданий.
-- Топ-5 курсов по числу студентов.
-- ═══════════════════════════════════════════════════════════════════

SELECT
    c.course_id,
    c.title,
    COUNT(DISTINCT e.student_id) AS students,
    COUNT(DISTINCT a.assignment_id) AS assignments
FROM postgres.public.courses c
LEFT JOIN postgres.public.enrollments e ON c.course_id = e.course_id
LEFT JOIN postgres.public.assignments a ON c.course_id = a.course_id
GROUP BY c.course_id, c.title
ORDER BY students DESC, assignments DESC
LIMIT 5;
