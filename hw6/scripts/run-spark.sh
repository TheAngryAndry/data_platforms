#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
source scripts/env.sh
exec "$SPARK_HOME/bin/spark-submit" \
  --master yarn --deploy-mode cluster \
  --name hw5-daily-sales \
  --driver-memory 512m --executor-memory 512m \
  --num-executors 2 --executor-cores 1 \
  --conf spark.driver.memoryOverhead=384 \
  --conf spark.executor.memoryOverhead=384 \
  --conf spark.dynamicAllocation.enabled=false \
  --conf spark.yarn.submit.waitAppCompletion=true \
  --conf spark.yarn.appMasterEnv.PYSPARK_PYTHON=/usr/bin/python3 \
  --conf spark.executorEnv.PYSPARK_PYTHON=/usr/bin/python3 \
  --conf spark.sql.shuffle.partitions=2 \
  --conf spark.ui.enabled=false \
  sales.py
