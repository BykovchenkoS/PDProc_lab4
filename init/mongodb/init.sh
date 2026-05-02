#!/bin/bash
set -e

echo "=== MongoDB Init: Importing submission_feedback.csv ==="
mongoimport --uri mongodb://localhost:27017/university \
  --collection submission_feedback \
  --type csv \
  --headerline \
  --drop \
  /docker-entrypoint-initdb.d/submission_feedback.csv

echo "=== MongoDB Init: Creating Trino schema collection ==="
mongosh mongodb://localhost:27017/university --quiet --eval '
db.trino_schema.drop();
db.trino_schema.insertMany([
  {
    table: "submission_feedback",
    fields: [
      {name: "submission_id", type: "integer"},
      {name: "rubric", type: "varchar"}
    ]
  }
]);
print("Trino schema collection created: 1 table registered");
'

echo "=== MongoDB Init: Complete ==="