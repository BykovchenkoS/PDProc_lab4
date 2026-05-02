-- Удаляем старые таблицы (если есть)
DROP TABLE IF EXISTS submission_feedback_flat CASCADE;
DROP TABLE IF EXISTS submission_feedback CASCADE;
DROP TABLE IF EXISTS submission_files_manifest CASCADE;
DROP TABLE IF EXISTS submissions CASCADE;
DROP TABLE IF EXISTS assignments CASCADE;
DROP TABLE IF EXISTS enrollments CASCADE;
DROP TABLE IF EXISTS courses CASCADE;
DROP TABLE IF EXISTS teachers CASCADE;
DROP TABLE IF EXISTS students CASCADE;

-- 1. Students
-- Источник: postgres/students.csv
CREATE TABLE students (
    student_id   INTEGER PRIMARY KEY,
    name         TEXT    NOT NULL,
    group_name   TEXT,
    enrollment_year INTEGER
);

-- 2. Teachers
-- Источник: postgres/teachers.csv
CREATE TABLE teachers (
    teacher_id   INTEGER PRIMARY KEY,
    name         TEXT    NOT NULL,
    department   TEXT
);

-- 3. Courses
-- Источник: postgres/courses.csv
CREATE TABLE courses (
    course_id    INTEGER PRIMARY KEY,
    title        TEXT    NOT NULL,
    teacher_id   INTEGER,
    semester     TEXT
);

-- 4. Enrollments
-- Источник: postgres/enrollments.csv
CREATE TABLE enrollments (
    student_id   INTEGER,
    course_id    INTEGER,
    enrolled_dt  TIMESTAMP,
    PRIMARY KEY (student_id, course_id)
);

-- 5. Assignments
-- Источник: postgres/assignments.csv
CREATE TABLE assignments (
    assignment_id INTEGER PRIMARY KEY,
    course_id     INTEGER,
    due_dt        TIMESTAMP,
    max_score     NUMERIC
);

-- 6. Submissions
-- Источник: postgres/submissions.csv
CREATE TABLE submissions (
    submission_id INTEGER PRIMARY KEY,
    assignment_id INTEGER,
    student_id    INTEGER,
    submitted_ts  TIMESTAMP,
    score         NUMERIC
);

-- 7. Submission Feedback (MongoDB → PG)
-- Источник: mongodb/submission_feedback.csv
-- rubric — сырой JSON-массив вида:
--   [{"criterion":"correctness","points":2,"comment":"ok"}, ...]
CREATE TABLE submission_feedback (
    _id            TEXT PRIMARY KEY,
    submission_id  INTEGER,
    teacher_id     INTEGER,
    ts             TIMESTAMP,
    rubric         JSONB,
    overall_comment TEXT
);

-- 8. Submission Feedback Flat
-- Развёрнутая (flattened) рубрика: каждая строка = один критерий оценки
CREATE TABLE submission_feedback_flat (
    id              SERIAL PRIMARY KEY,
    submission_id   INTEGER,
    teacher_id      INTEGER,
    ts              TIMESTAMP,
    criterion       TEXT,
    points          NUMERIC,
    comment         TEXT,
    overall_comment TEXT
);

-- 9. Submission Files Manifest (MinIO → PG)
-- Источник: minio/submission_files_manifest.csv
CREATE TABLE submission_files_manifest (
    assignment_id   INTEGER,
    student_id      INTEGER,
    submission_id   INTEGER,
    file_path       TEXT,
    size_kb         NUMERIC
);

CREATE INDEX idx_courses_teacher    ON courses(teacher_id);
CREATE INDEX idx_enrollments_student ON enrollments(student_id);
CREATE INDEX idx_enrollments_course  ON enrollments(course_id);
CREATE INDEX idx_assignments_course  ON assignments(course_id);
CREATE INDEX idx_submissions_assignment ON submissions(assignment_id);
CREATE INDEX idx_submissions_student   ON submissions(student_id);
CREATE INDEX idx_feedback_submission ON submission_feedback(submission_id);
CREATE INDEX idx_feedback_flat_submission ON submission_feedback_flat(submission_id);
CREATE INDEX idx_feedback_flat_criterion ON submission_feedback_flat(criterion);
CREATE INDEX idx_manifest_submission ON submission_files_manifest(submission_id);
