
SELECT
    a.course_id,
    ROUND(AVG(s.score), 2) AS avg_score,
    ROUND(
        COUNT(*) FILTER (WHERE s.submitted_ts > a.due_dt) * 100.0 / COUNT(*),
        2
    ) AS late_pct,
    ROUND(AVG(m.size_kb), 2) AS avg_file_size,
    ROUND(AVG(corr.correctness_pts), 2) AS avg_correctness,
    COUNT(*) AS submissions
FROM postgres.public.submissions s
JOIN postgres.public.assignments a ON s.assignment_id = a.assignment_id
LEFT JOIN iceberg.university.submission_files_manifest m
    ON s.submission_id = m.submission_id
LEFT JOIN (
    SELECT
        fb.submission_id,
        AVG(CAST(JSON_EXTRACT_SCALAR(elem, '$.points') AS DOUBLE)) AS correctness_pts
    FROM mongodb.university.submission_feedback fb,
         UNNEST(CAST(JSON_PARSE(fb.rubric) AS ARRAY(JSON))) AS t(elem)
    WHERE JSON_EXTRACT_SCALAR(elem, '$.criterion') = 'correctness'
    GROUP BY fb.submission_id
) corr ON s.submission_id = corr.submission_id
GROUP BY a.course_id
ORDER BY avg_score DESC;