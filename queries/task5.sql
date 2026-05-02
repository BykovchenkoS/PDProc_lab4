WITH avg_sizes AS (
    -- 5.1. Средний размер файла для каждого задания
    SELECT
        '5.1_avg_size' AS section,
        CAST(a.assignment_id AS VARCHAR) AS col1,
        CAST(a.course_id AS VARCHAR) AS col2,
        CAST(ROUND(AVG(m.size_kb), 2) AS VARCHAR) AS col3,
        CAST(COUNT(*) AS VARCHAR) AS col4,
        NULL AS col5
    FROM iceberg.university.submission_files_manifest m
    JOIN postgres.public.assignments a ON m.assignment_id = a.assignment_id
    GROUP BY a.assignment_id, a.course_id
),
top10_files AS (
    -- 5.2. 10 самых больших файлов
    SELECT
        '5.2_top10_files' AS section,
        CAST(m.submission_id AS VARCHAR) AS col1,
        CAST(m.assignment_id AS VARCHAR) AS col2,
        m.file_path AS col3,
        CAST(m.size_kb AS VARCHAR) AS col4,
        NULL AS col5
    FROM iceberg.university.submission_files_manifest m
    ORDER BY m.size_kb DESC
    LIMIT 10
),
missing_files AS (
    -- 5.3. Есть submission, но нет файла
    SELECT
        '5.3_missing_files' AS section,
        CAST(s.submission_id AS VARCHAR) AS col1,
        CAST(s.student_id AS VARCHAR) AS col2,
        CAST(s.assignment_id AS VARCHAR) AS col3,
        CAST(s.score AS VARCHAR) AS col4,
        NULL AS col5
    FROM postgres.public.submissions s
    LEFT JOIN iceberg.university.submission_files_manifest m
        ON s.submission_id = m.submission_id
    WHERE m.submission_id IS NULL
)
SELECT * FROM avg_sizes
UNION ALL
SELECT * FROM top10_files
UNION ALL
SELECT * FROM missing_files
ORDER BY section, col1;
