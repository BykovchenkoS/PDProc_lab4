-- Загрузка CSV через COPY + разворачивание
-- JSON-рубрики в submission_feedback_flat

-- PostgreSQL CSV

-- 1. students
COPY students(student_id, name, group_name, enrollment_year)
FROM '/csv/postgres/students.csv'
WITH (FORMAT csv, HEADER true, DELIMITER ',');

-- 2. teachers
COPY teachers(teacher_id, name, department)
FROM '/csv/postgres/teachers.csv'
WITH (FORMAT csv, HEADER true, DELIMITER ',');

-- 3. courses
COPY courses(course_id, title, teacher_id, semester)
FROM '/csv/postgres/courses.csv'
WITH (FORMAT csv, HEADER true, DELIMITER ',');

-- 4. enrollments
COPY enrollments(student_id, course_id, enrolled_dt)
FROM '/csv/postgres/enrollments.csv'
WITH (FORMAT csv, HEADER true, DELIMITER ',');

-- 5. assignments
COPY assignments(assignment_id, course_id, due_dt, max_score)
FROM '/csv/postgres/assignments.csv'
WITH (FORMAT csv, HEADER true, DELIMITER ',');

-- 6. submissions
COPY submissions(submission_id, assignment_id, student_id, submitted_ts, score)
FROM '/csv/postgres/submissions.csv'
WITH (FORMAT csv, HEADER true, DELIMITER ',');


-- MongoDB CSV (feedback с JSON)

-- 7. submission_feedback (сырая загрузка)
COPY submission_feedback(_id, submission_id, teacher_id, ts, rubric, overall_comment)
FROM '/csv/mongodb/submission_feedback.csv'
WITH (FORMAT csv, HEADER true, DELIMITER ',');

-- 8. Разворачиваем JSON-рубрику в плоскую таблицу
-- rubric выглядит как:
--   [{"criterion":"correctness","points":2,"comment":"ok"},
--    {"criterion":"report","points":3,"comment":"good"},
--    {"criterion":"style","points":1,"comment":"clean"},
--    {"criterion":"tests","points":2,"comment":"pass"}]
INSERT INTO submission_feedback_flat
    (submission_id, teacher_id, ts, criterion, points, comment, overall_comment)
SELECT
    sf.submission_id,
    sf.teacher_id,
    sf.ts,
    elem->>'criterion'        AS criterion,
    CAST(elem->>'points' AS NUMERIC) AS points,
    elem->>'comment'          AS comment,
    sf.overall_comment
FROM submission_feedback sf,
     jsonb_array_elements(sf.rubric) AS elem;


-- MinIO CSV (manifest файлов)

-- 9. submission_files_manifest
COPY submission_files_manifest(assignment_id, student_id, submission_id, file_path, size_kb)
FROM '/csv/minio/submission_files_manifest.csv'
WITH (FORMAT csv, HEADER true, DELIMITER ',');


-- Выводим количество строк
SELECT 'students'                  AS tbl, COUNT(*) AS rows FROM students;
SELECT 'teachers'                  AS tbl, COUNT(*) AS rows FROM teachers;
SELECT 'courses'                   AS tbl, COUNT(*) AS rows FROM courses;
SELECT 'enrollments'               AS tbl, COUNT(*) AS rows FROM enrollments;
SELECT 'assignments'               AS tbl, COUNT(*) AS rows FROM assignments;
SELECT 'submissions'               AS tbl, COUNT(*) AS rows FROM submissions;
SELECT 'submission_feedback'       AS tbl, COUNT(*) AS rows FROM submission_feedback;
SELECT 'submission_feedback_flat'  AS tbl, COUNT(*) AS rows FROM submission_feedback_flat;
SELECT 'submission_files_manifest' AS tbl, COUNT(*) AS rows FROM submission_files_manifest;

-- Проверяем разные критерии в рубрике
SELECT DISTINCT criterion FROM submission_feedback_flat ORDER BY criterion;
