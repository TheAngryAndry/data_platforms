#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
source scripts/env.sh
test -x "$JAVA_HOME/bin/java"
test -x "$HADOOP_HOME/bin/hdfs"
test -x "$HADOOP_HOME/bin/yarn"
test -x "$SPARK_HOME/bin/spark-submit"
test -x "$HIVE_HOME/bin/beeline"
test -f "$HADOOP_CONF_DIR/core-site.xml"
test -f "$HADOOP_CONF_DIR/yarn-site.xml"
/usr/bin/python3 -c 'import sys; assert (3, 10) <= sys.version_info < (3, 15), "Prefect requires Python 3.10–3.14"'
sudo apt-get update -qq
sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq python3-venv util-linux
/usr/bin/python3 -m venv .venv
.venv/bin/python -m pip install -r requirements.txt
.venv/bin/prefect version
