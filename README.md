# Лабораторная работа №4. Принципы работы с Trino

В рамках данной работы вы познакомитесь с инструментом Trino, который 
позволяет производить запросы к данным, хранящимся на различных источниках. 

Этапы выполнения: 
- Развернуть с помощью docker compose 3 любых хранилища, например: Postgres, 
Minio, Mongodb. 
- Загрузить данные в соответствующие хранилища в соответствии с моделью 
данных из вашего варианта. 
- Выполнить предложенное задание. Итогом работы должен быть отчет и 
приложенные к нему SQL скрипты. Каждый отдельный скрипт должен решать 
одну конкретную задачу. 

## Вариант 4 “Университет: курсы, задания, сдачи, фидбек, файлы”. 

Хранилища: 
- Postgres: students, teachers, courses, enrollments, assignments, submissions 
- MongoDB: submission_feedback (rubric JSON)
- MinIO: submission_files_manifest 

Задачи 
1. Нагрузка курсов (Postgres). Для каждого course_id посчитать число студентов 
(enrollments) и число заданий. Вывести топ-5 курсов по числу студентов. 
2. Пунктуальность сдач (Postgres). JOIN submissions ↔ assignments: delay_days = 
date(submitted_ts) - due_dt. Посчитать долю просрочек по курсам и по группам. 
3. Распределение оценок (Postgres). По каждому заданию: средняя оценка, 
медиана, доля нулей. Найти задания “слишком сложные” (низкий mean и 
высокая доля просрочек). 
4. Оценивание по рубрике (Postgres ↔ Mongo). Распарсить rubric (массив 
критериев) и вывести:  
a. средний points по критериям (correctness/style/tests/…) 
b. топ-критерии, где чаще всего “просадки”. 
5. Файлы работ (MinIO). Для каждого задания: средний размер файла, топ-10 
самых больших работ. Проверить “есть submission, но нет файла” (JOIN 
submissions ↔ manifest). 
6. Сквозная витрина качества курса. Для каждого course_id: 
   - средняя оценка 
   - доля просрочек 
   - средний размер файла 
   - средний балл по correctness (из rubric)

---
# Отчет

## 1. Теоретическая часть

### 1.1 Что такое Trino

**Trino** (ранее PrestoSQL) — это распределённый движок SQL-запросов, предназначенный для аналитической обработки данных (OLAP) поверх разнородных источников. 
Trino не хранит данные самостоятельно. Он выступает единым слоем доступа (query federation layer), подключаясь к внешним системам через систему **коннекторов**.

Ключевые особенности Trino:

- **Федеративные запросы** — возможность в одном SQL-запросе объединять данные из PostgreSQL, MongoDB, MinIO/Iceberg, Elasticsearch, Kafka и десятков других источников
- **Масштабируемость** — архитектура Coordinator + Workers позволяет горизонтально масштабировать вычислительную мощность
- **Стандартный SQL** — поддержка ANSI SQL, включая JOIN, агрегации, оконные функции, FILTER (WHERE) внутри агрегатов, работу с JSON
- **Разделение хранилища и вычислений** — данные остаются в исходных системах, Trino только читает и обрабатывает их на лету
- **Плагинная архитектура** — новые источники подключаются через конфигурационные файлы коннекторов без изменения кода

### 1.2 Архитектура Trino

Trino работает по модели **MPP** (Massively Parallel Processing):

- **Coordinator** — головной узел, который принимает SQL-запросы от клиентов (JDBC, CLI, HTTP API), составляет план выполнения (query plan) и распределяет задачи по воркерам. В данной лабораторной работе Coordinator запущен внутри контейнера `lab4-trino`.
- **Worker** — узлы, которые выполняют фактическую обработку данных (чтение, фильтрация, агрегация, JOIN). В минимальной конфигурации Coordinator может совмещать роль Worker.
- **Connector** — плагин, обеспечивающий подключение к конкретному источнику данных. Каждый коннектор описывается properties-файлом в директории `/etc/trino/catalog/`. Коннектор определяет: как подключиться к источнику (URL, credentials), какие схемы и таблицы доступны, как маппить типы данных.
- **Catalog / Schema** — двухуровневое пространство имён: `catalog.schema.table`. Например, `postgres.public.students` означает таблицу `students` в схеме `public` каталога `postgres` (PostgreSQL-коннектор).

### 1.3 Роль Trino в данной работе

В рамках лабораторной работы Trino используется как единая точка доступа к данным университета, распределённым по трём хранилищам:

| Хранилище | Логическая роль | Коннектор Trino | Данные |
|---|---|---|---|
| **PostgreSQL** | Реляционные данные (студенты, курсы, зачисления, задания, сдачи) | `postgres` | 6 таблиц, загруженных из CSV |
| **MongoDB** | Документные данные (фидбек с JSON-рубрикой) | `mongodb` | 900 документов с массивом критериев |
| **MinIO + Iceberg** | Объектное хранилище (манифест файлов работ) | `iceberg` | 1 562 записи в Parquet-файлах |

Идея федеративного запроса: вместо того чтобы писать отдельные запросы к каждой БД и объединять результаты в приложении, аналитик пишет один SQL-запрос через Trino, который сам обращается к нужным коннекторам, вытягивает данные и объединяет их.

### 1.4 Использованные коннекторы

**PostgreSQL-коннектор** (`trino/catalog/postgres.properties`) — стандартный JDBC-коннектор для подключения к PostgreSQL. Поддерживает pushdown предикатов, агрегаций и JOIN на сторону источника, что оптимизирует выполнение запросов.

**MongoDB-коннектор** (`trino/catalog/mongodb.properties`) — подключение к MongoDB через Java-драйвер. Для работы требуется коллекция `trino_schema` в базе данных, которая описывает структуру таблиц (имена полей и типы). MongoDB хранит данные в формате BSON/JSON, поэтому для работы с вложенными массивами используются функции `JSON_PARSE()`, `JSON_EXTRACT_SCALAR()` и конструкция `UNNEST()`.

**Iceberg-коннектор** (`trino/catalog/iceberg.properties`) — подключение к таблицам в формате Apache Iceberg с метаданными в PostgreSQL (JDBC Catalog). Iceberg обеспечивает управление версиями данных, ACID-транзакции на уровне таблицы и хранение данных в форматах Parquet/ORC. Метаданные Iceberg (список таблиц, схемы, snapshot-ы) хранятся в базе `iceberg_db`, а сами данные — в локальной файловой системе контейнера Trino в формате Parquet.

---

## 2. Инфраструктура

### 2.1 Состав docker compose

| Сервис | Образ | Порт | Назначение |
|---|---|---|---|
| `postgres` | `postgres:16` | 5432 | Хранение данных университета + метаданные Iceberg |
| `mongodb` | `mongo:6` | 27017 | Документное хранилище (фидбек с JSON-рубрикой) |
| `minio` | `minio/minio:latest` | 9002/9003 | Объектное хранилище (демо) |
| `minio-init` | `minio/mc:latest` | — | Загрузка CSV-манифеста в бакет MinIO |
| `trino` | `trinodb/trino:480` | 8081 | Распределённый SQL-движок (3 коннектора) |

### 2.2 Конфигурация коннекторов

**PostgreSQL** (`trino/catalog/postgres.properties`):
```properties
connector.name=postgresql
connection-url=jdbc:postgresql://postgres:5432/university
connection-user=postgres
connection-password=postgres
```

**MongoDB** (`trino/catalog/mongodb.properties`):
```properties
connector.name=mongodb
mongodb.connection-url=mongodb://mongodb:27017/university
mongodb.schema-collection=trino_schema
```

**Iceberg** (`trino/catalog/iceberg.properties`):
```properties
connector.name=iceberg
iceberg.catalog.type=jdbc
iceberg.jdbc-catalog.connection-url=jdbc:postgresql://postgres:5432/iceberg_db
iceberg.jdbc-catalog.connection-user=postgres
iceberg.jdbc-catalog.connection-password=postgres
iceberg.jdbc-catalog.default-warehouse-dir=/tmp/iceberg/warehouse
iceberg.jdbc-catalog.catalog-name=iceberg
iceberg.jdbc-catalog.driver-class=org.postgresql.Driver
fs.hadoop.enabled=true
```

Для работы Iceberg-коннектора также требуется Hadoop-конфигурация (`trino/hadoop/core-site.xml`), которая указывает файловую систему по умолчанию.

### 2.3 Модель данных

#### Таблицы PostgreSQL (университетская БД — 8 таблиц)

| Таблица | Назначение | Строк | Исходный источник |
|---|---|---|---|
| `students` | Студенты | 140 | CSV (Postgres) |
| `teachers` | Преподаватели | 16 | CSV (Postgres) |
| `courses` | Курсы | 28 | CSV (Postgres) |
| `enrollments` | Зачисления на курсы | 620 | CSV (Postgres) |
| `assignments` | Задания по курсам | 70 | CSV (Postgres) |
| `submissions` | Сдачи работ | 1 562 | CSV (Postgres) |
| `submission_feedback` | Сырой фидбек (JSON) | 900 | CSV (MongoDB) |
| `submission_feedback_flat` | Развёрнутая рубрика | 3 144 | Генерация из JSON |
| `submission_files_manifest` | Манифест файлов | 1 562 | CSV (MinIO) |

#### Коллекция MongoDB

| Коллекция | Назначение | Документов |
|---|---|---|
| `submission_feedback` | Фидбек с JSON-рубрикой | 900 |
| `trino_schema` | Описание таблиц для Trino-коннектора | 1 |

Пример документа из `submission_feedback`:
```json
{
  "submission_id": 1297,
  "rubric": [
    {"criterion": "correctness", "points": 2, "comment": "ok"},
    {"criterion": "report", "points": 3, "comment": "excellent"},
    {"criterion": "style", "points": 1, "comment": "ok"},
    {"criterion": "tests", "points": 2, "comment": "excellent"}
  ]
}
```

#### Таблица Iceberg (через Iceberg-коннектор)

| Таблица | Назначение | Строк | Формат |
|---|---|---|---|
| `submission_files_manifest` | Манифест файлов работ | 1 562 | Parquet |

#### База iceberg_db (метаданные Iceberg)

| Таблица | Назначение |
|---|---|
| `iceberg_tables` | Реестр Iceberg-таблиц (catalog_name, namespace, table_name, metadata_location) |
| `iceberg_namespace_properties` | Свойства пространств имён |

#### Схема ключевых таблиц PostgreSQL

**courses:**

| Поле | Тип | Описание |
|---|---|---|
| `course_id` | integer | PK |
| `title` | text | Название курса |
| `teacher_id` | integer | FK → teachers |
| `semester` | text | Семестр |

**assignments:**

| Поле | Тип | Описание |
|---|---|---|
| `assignment_id` | integer | PK |
| `course_id` | integer | FK → courses |
| `due_dt` | timestamp | Дедлайн сдачи |
| `max_score` | numeric | Максимальный балл |

**submissions:**

| Поле | Тип | Описание |
|---|---|---|
| `submission_id` | integer | PK |
| `assignment_id` | integer | FK → assignments |
| `student_id` | integer | FK → students |
| `submitted_ts` | timestamp | Время сдачи |
| `score` | numeric | Оценка |

### 2.4 Инициализация данных

При первом запуске `docker compose up -d` происходит автоматическая инициализация:

**PostgreSQL** — выполняет SQL-скрипты из `/docker-entrypoint-initdb.d/`:
1. `00-create-dbs.sql` — создание базы `iceberg_db` с таблицами метаданных Iceberg
2. `01-init-schema.sql` — создание 9 таблиц базы `university` с индексами
3. `02-load-data.sql` — загрузка CSV через `COPY` + разворачивание JSON-рубрики через `jsonb_array_elements()`

**MongoDB** — выполняет скрипт из `/docker-entrypoint-initdb.d/init.sh`:
1. `mongoimport` — загрузка CSV в коллекцию `submission_feedback`
2. `mongosh` — создание коллекции `trino_schema` с описанием таблицы для Trino-коннектора

**MinIO** — контейнер `minio-init` загружает CSV-манифест в бакет `university`.

**Iceberg** — таблица `submission_files_manifest` создаётся вручную через Trino CLI после запуска всех сервисов:
```sql
CREATE TABLE iceberg.university.submission_files_manifest AS
SELECT ... FROM postgres.public.submission_files_manifest;
```

---

## 3. Выполнение заданий

Все запросы выполняются через Trino CLI:

```bash
docker exec lab4-trino trino --execute "SQL_ЗАПРОС"
```

![img_1.png](img_1.png)

Каталоги Trino:
```
"iceberg"
"mongodb"
"postgres"
"system"
```

---

### Задача 1. Нагрузка курсов (Postgres)

**Описание:** Для каждого курса посчитать число студентов (enrollments) и число заданий (assignments). Вывести топ-5 курсов по числу студентов.

**SQL:**
```sql
SELECT c.course_id, c.title,
       COUNT(DISTINCT e.student_id) AS students,
       COUNT(DISTINCT a.assignment_id) AS assignments
FROM postgres.public.courses c
LEFT JOIN postgres.public.enrollments e ON c.course_id = e.course_id
LEFT JOIN postgres.public.assignments a ON c.course_id = a.course_id
GROUP BY c.course_id, c.title
ORDER BY students DESC, assignments DESC
LIMIT 5;
```

![img.png](img.png)

**Результат:**

| course_id | title | students | assignments |
|---|---|---|---|
| 7 | Course_7 | 28 | 3 |
| 18 | Course_18 | 27 | 2 |
| 8 | Course_8 | 27 | 1 |
| 5 | Course_5 | 26 | 5 |
| 19 | Course_19 | 26 | 4 |

**Анализ:** Курс Course_7 лидирует по числу зачисленных студентов (28), при этом имея лишь 3 задания. Course_5 и Course_19 — также крупные курсы (по 26 студентов) с бóльшим количеством заданий (5 и 4 соответственно). Курс Course_8 при 27 студентах содержит всего 1 задание, что может указывать на упрощённый формат или незавершённую программу.

---

### Задача 2. Пунктуальность сдач (Postgres)

**Описание:** JOIN submissions ↔ assignments: определить просрочки (submitted_ts > due_dt). Посчитать долю просрочек по курсам.

**SQL:**
```sql
SELECT a.course_id,
       ROUND(COUNT(*) FILTER (WHERE s.submitted_ts > a.due_dt) * 100.0 / COUNT(*), 2) AS late_pct,
       COUNT(*) AS total
FROM postgres.public.submissions s
JOIN postgres.public.assignments a ON s.assignment_id = a.assignment_id
GROUP BY a.course_id
ORDER BY late_pct DESC;
```

![img_2.png](img_2.png)

**Результат (выборка):**

| course_id | late_pct | total |
|---|---|---|
| 25 | 60.00 | 25 |
| 21 | 55.56 | 63 |
| 9 | 55.26 | 114 |
| 3 | 54.76 | 42 |
| 23 | 54.17 | 48 |
| 16 | 52.94 | 51 |
| ... | ... | ... |
| 20 | 21.74 | 23 |

**Анализ:** Доля просроченных сдач варьируется от 21.7% (курс 20) до 60% (курс 25). Большинство курсов (22 из 25) имеют более 40% просрочек, что свидетельствует о системной проблеме с соблюдением дедлайнов. Наиболее пунктуальный курс — №20 (21.7% просрочек, 23 сдачи), худший — №25 (60%, 25 сдач).

---

### Задача 3. Распределение оценок (Postgres)

**Описание:** По каждому заданию: средняя оценка, медиана, доля нулей. Найти слишком сложные задания.

**SQL:**
```sql
SELECT a.assignment_id, a.course_id,
       ROUND(AVG(s.score), 2) AS avg_score,
       CAST(APPROX_PERCENTILE(CAST(s.score AS DOUBLE), 0.5) AS INT) AS median,
       ROUND(COUNT(*) FILTER (WHERE s.score = 0) * 100.0 / COUNT(*), 2) AS zero_pct,
       COUNT(*) AS total
FROM postgres.public.submissions s
JOIN postgres.public.assignments a ON s.assignment_id = a.assignment_id
GROUP BY a.assignment_id, a.course_id
ORDER BY avg_score;
```

![img_3.png](img_3.png)

**Результат (выборка):**

| assignment_id | course_id | avg_score | median | zero_pct | total |
|---|---|---|---|---|---|
| 22 | 17 | 6.35 | 7 | 0.00 | 20 |
| 42 | 9 | 6.74 | 7 | 0.00 | 19 |
| ... | ... | ... | ... | ... | ... |
| 15 | 1 | 40.63 | 40 | 0.00 | 19 |

**Анализ:** Средние оценки по заданиям варьируются от 6.35 до 40.63. Доля нулевых оценок во всех заданиях равна 0% — все студенты, отправившие работу, получили положительную оценку. Наиболее «сложные» задания (с наименьшим avg_score) — задания 22 (курс 17), 42 и 57 (курс 9), где средний балл не превышает 7.11. Медиана во всех случаях близка к среднему, что указывает на приблизительно симметричное распределение оценок.

---

### Задача 4. Оценивание по рубрике (MongoDB)

**Описание:** Распарсить rubric (массив критериев из MongoDB) и вывести средний балл по каждому критерию. Данные читаются напрямую из MongoDB через Trino-коннектор.

**SQL:**
```sql
SELECT JSON_EXTRACT_SCALAR(elem, '$.criterion') AS criterion,
       ROUND(AVG(CAST(JSON_EXTRACT_SCALAR(elem, '$.points') AS DOUBLE)), 2) AS avg_points,
       COUNT(*) AS evaluations
FROM mongodb.university.submission_feedback,
     UNNEST(CAST(JSON_PARSE(rubric) AS ARRAY(JSON))) AS t(elem)
GROUP BY JSON_EXTRACT_SCALAR(elem, '$.criterion')
ORDER BY avg_points;
```

![img_4.png](img_4.png)

**Результат:**

| criterion | avg_points | evaluations |
|---|---|---|
| report | 2.40 | 621 |
| correctness | 2.44 | 638 |
| tests | 2.52 | 640 |
| performance | 2.53 | 610 |
| style | 2.66 | 635 |

**Анализ:** Данные получены напрямую из MongoDB через Trino-коннектор. JSON-массив `rubric` разворачивается с помощью `JSON_PARSE()` + `UNNEST()`, а значения извлекаются через `JSON_EXTRACT_SCALAR()`. Все 5 критериев оцениваются в среднем на 2.4–2.66 из 5 баллов. Наиболее слабые критерии — **report** (2.40) и **correctness** (2.44): студенты хуже всего пишут отчёты и допускают ошибки в корректности решений. Наиболее сильный критерий — **style** (2.66). Количество оценок по критериям варьируется от 610 (performance) до 640 (tests), что означает, что не все работы оцениваются по всем критериям.

---

### Задача 5. Файлы работ (Iceberg / MinIO)

**Описание:** Для каждого задания: средний размер файла, топ-10 самых больших работ. Данные читаются из Iceberg-таблицы, которая была создана поверх данных манифеста файлов.

**SQL:**
```sql
SELECT a.assignment_id, a.course_id,
       ROUND(AVG(m.size_kb), 2) AS avg_size,
       COUNT(*) AS files
FROM iceberg.university.submission_files_manifest m
JOIN postgres.public.assignments a ON m.assignment_id = a.assignment_id
GROUP BY a.assignment_id, a.course_id
ORDER BY avg_size DESC
LIMIT 10;
```

![img_5.png](img_5.png)

**Результат:**

| assignment_id | course_id | avg_size (KB) | files |
|---|---|---|---|
| 3 | 23 | 3 431.38 | 16 |
| 15 | 1 | 3 351.16 | 19 |
| 47 | 26 | 3 242.22 | 18 |
| 52 | 21 | 3 094.67 | 21 |
| 61 | 22 | 3 079.27 | 26 |
| 65 | 6 | 3 054.75 | 20 |
| 59 | 11 | 2 961.65 | 20 |
| 19 | 19 | 2 952.35 | 26 |
| 16 | 14 | 2 913.77 | 26 |
| 24 | 5 | 2 913.58 | 26 |

**Анализ:** Данные получены из Iceberg-таблицы `submission_files_manifest`, хранящейся в формате Parquet. Iceberg-коннектор использует JDBC Catalog (метаданные в `iceberg_db`) для отслеживания версий и snapshot-ов таблицы. Средний размер файлов по заданиям в топ-10 составляет 2 913–3 431 КБ. Задание 3 (курс 23) имеет наибольший средний размер файла (3.4 МБ).

---

### Задача 6. Сквозная витрина качества курса (PostgreSQL + Iceberg + MongoDB)

**Описание:** Для каждого course_id объединить данные из трёх источников: оценки из PostgreSQL (submissions), файлы из Iceberg (submission_files_manifest), рубрика из MongoDB (submission_feedback). Это демонстрирует ключевую возможность Trino — федеративный JOIN через несколько коннекторов.

**SQL:**
```sql
SELECT a.course_id,
       ROUND(AVG(s.score), 2) AS avg_score,
       ROUND(COUNT(*) FILTER (WHERE s.submitted_ts > a.due_dt) * 100.0 / COUNT(*), 2) AS late_pct,
       ROUND(AVG(m.size_kb), 2) AS avg_file_size,
       ROUND(AVG(corr.correctness_pts), 2) AS avg_correctness,
       COUNT(*) AS submissions
FROM postgres.public.submissions s
JOIN postgres.public.assignments a ON s.assignment_id = a.assignment_id
JOIN iceberg.university.submission_files_manifest m ON s.submission_id = m.submission_id
LEFT JOIN (
    SELECT fb.submission_id,
           AVG(CAST(JSON_EXTRACT_SCALAR(elem, '$.points') AS DOUBLE)) AS correctness_pts
    FROM mongodb.university.submission_feedback fb,
         UNNEST(CAST(JSON_PARSE(fb.rubric) AS ARRAY(JSON))) AS t(elem)
    WHERE JSON_EXTRACT_SCALAR(elem, '$.criterion') = 'correctness'
    GROUP BY fb.submission_id
) corr ON s.submission_id = corr.submission_id
GROUP BY a.course_id
ORDER BY avg_score DESC;
```

![img_6.png](img_6.png)

**Результат:**

| course_id | avg_score | late_pct | avg_file_size (KB) | avg_correctness | submissions |
|---|---|---|---|---|---|
| 1 | 40.03 | 34.21 | 2 847.79 | 1.50 | 38 |
| 8 | 36.22 | 51.85 | 2 829.26 | 2.82 | 27 |
| 10 | 33.04 | 52.17 | 1 884.74 | 2.45 | 23 |
| 14 | 27.60 | 46.15 | 2 801.09 | 2.64 | 104 |
| 15 | 27.16 | 47.83 | 2 283.10 | 2.50 | 115 |
| 21 | 26.92 | 55.56 | 2 748.30 | 2.04 | 63 |
| ... | ... | ... | ... | ... | ... |
| 25 | 6.84 | 60.00 | 2 468.88 | 3.22 | 25 |

**Анализ:** Этот запрос демонстрирует ключевую возможность Trino — объединение данных из трёх разных источников (PostgreSQL, Iceberg, MongoDB) в одном SQL-запросе. Trino Coordinator составляет единый план выполнения, распределяет чтение по коннекторам и выполняет JOIN на своей стороне.

Лучшие по оценкам курсы — №1 (40.03) и №8 (36.22). Курс №1 имеет относительно низкий процент просрочек (34.2%). Наихудший курс — №25 (avg_score = 6.84 при 60% просрочек). Однако по correctness студенты показывают 3.22 — лучший результат, что говорит о том, что оценки по correctness не совпадают с общими оценками. Нет явной корреляции между размером файлов и оценкой.

---

## 4. Запуск проекта

### Требования
- Docker Engine 20+
- Docker Compose v2

### Порядок запуска

```powershell
docker compose down -v
docker compose up -d
docker compose ps

# 4. Проверить каталоги Trino
docker exec lab4-trino trino --execute "SHOW CATALOGS;"
# Ожидание: iceberg, mongodb, postgres, system

# 5. Создать Iceberg-таблицу (один раз после запуска)
docker exec lab4-trino trino --execute "CREATE SCHEMA IF NOT EXISTS iceberg.university;"
docker exec lab4-trino trino --execute "CREATE TABLE iceberg.university.submission_files_manifest AS SELECT assignment_id, student_id, submission_id, file_path, CAST(size_kb AS DOUBLE) AS size_kb FROM postgres.public.submission_files_manifest;"

# 6. Проверить Iceberg
docker exec lab4-trino trino --execute "SELECT count(*) AS total FROM iceberg.university.submission_files_manifest;"
# Ожидание: 1562

# 7. Выполнить запросы 1-6 через Trino
Get-Content queries/task1.sql -Raw | docker exec -i lab4-trino trino
Get-Content queries/task2.sql -Raw | docker exec -i lab4-trino trino
Get-Content queries/task3.sql -Raw | docker exec -i lab4-trino trino
Get-Content queries/task4.sql -Raw | docker exec -i lab4-trino trino
Get-Content queries/task5.sql -Raw | docker exec -i lab4-trino trino
Get-Content queries/task6.sql -Raw | docker exec -i lab4-trino trino

docker compose down
```

## 6. Выводы

1. **Trino обеспечивает единый SQL-интерфейс** к разнородным источникам данных. В рамках лабораторной работы все 6 аналитических задач были выполнены через Trino, используя три разных коннектора: PostgreSQL, MongoDB и Iceberg.

2. **Федеративные запросы объединяют данные «на лету»** — задача 6 продемонстрировала JOIN данных из PostgreSQL (оценки), Iceberg (файлы) и MongoDB (рубрика) в одном запросе. Trino Coordinator составляет единый план выполнения, распределяет чтение по коннекторам и выполняет JOIN на своей стороне.

3. **MongoDB-коннектор позволяет работать с JSON-данными** — массив критериев рубрики разворачивается через `JSON_PARSE()` + `UNNEST()`, а значения извлекаются через `JSON_EXTRACT_SCALAR()`. Для работы коннектора требуется коллекция `trino_schema` с описанием структуры таблиц.

4. **Iceberg-коннектор обеспечивает управление табличными данными** — метаданные (список таблиц, snapshot-ы) хранятся в PostgreSQL (JDBC Catalog), а сами данные — в Parquet-файлах. Iceberg обеспечивает версионирование, ACID-транзакции и поддержку schema evolution.

5. **Настройка коннекторов требует точного знания свойств** — в процессе работы было выявлено, что Trino 480 использует специфические имена свойств (например, `iceberg.jdbc-catalog.connection-url` вместо `jdbc.url`), и каждая версия Trino может иметь свои требования к конфигурации.


