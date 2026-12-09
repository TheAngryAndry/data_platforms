"""Run on team-01-en; Spark driver and executors run in YARN containers."""
import os
from pathlib import Path
import shlex
import subprocess

from prefect import flow, get_run_logger, task
from prefect.cache_policies import NO_CACHE

ROOT = Path(__file__).resolve().parent
INPUT = "hdfs://team-01-nn:8020/user/team/hw5/input/sales.csv"


def run(*command: str) -> None:
    get_run_logger().info("Running: %s", shlex.join(command))
    subprocess.run(command, cwd=ROOT, check=True)


@task(name="check-hdfs-input", cache_policy=NO_CACHE)
def check_input() -> None:
    hadoop = os.environ.get("HADOOP_HOME", "/opt/hadoop")
    # This RPC checks the connection to HDFS and the preloaded, nonempty file.
    run(f"{hadoop}/bin/hdfs", "dfs", "-test", "-s", INPUT)
    run(f"{hadoop}/bin/yarn", "node", "-list", "-states", "RUNNING")


@task(name="spark-on-yarn", cache_policy=NO_CACHE)
def transform() -> None:
    # spark-submit waits for the final YARN state and returns nonzero on failure.
    run("bash", "scripts/run-spark.sh")


@task(name="save-hive-table", cache_policy=NO_CACHE)
def save_table() -> None:
    run("bash", "scripts/beeline.sh", "-f", "sql/daily-sales.sql")


@task(name="check-hive-table", cache_policy=NO_CACHE)
def check_table() -> None:
    run("bash", "scripts/check-table.sh")


@flow(name="hw5-daily-sales", log_prints=True)
def daily_sales() -> None:
    # Direct task calls are synchronous: failures stop downstream execution.
    check_input()
    transform()
    save_table()
    check_table()
    get_run_logger().info("Table hw5.daily_sales matches data/expected.tsv")


if __name__ == "__main__":
    daily_sales()
