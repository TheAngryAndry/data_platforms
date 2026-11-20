#!/usr/bin/env bash
# Source from scripts running on the edge node.
export JAVA_HOME=${JAVA_HOME:-/usr/lib/jvm/java-11-openjdk-amd64}
export HADOOP_HOME=${HADOOP_HOME:-/opt/hadoop}
export HADOOP_CONF_DIR=${HADOOP_CONF_DIR:-/etc/hadoop/yarn-conf}
export HIVE_HOME=${HIVE_HOME:-/opt/hive}
export HIVE_CONF_DIR=${HIVE_CONF_DIR:-/etc/hive/client}
export SPARK_HOME=${SPARK_HOME:-/opt/spark}
export HADOOP_HEAPSIZE=256
# Prefect uses its own venv; Spark uses the same system Python on both workers.
export PYSPARK_PYTHON=/usr/bin/python3
