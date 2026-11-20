"""Validate the actual transformations and Parquet schema without HDFS/YARN."""
from pathlib import Path
import os
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
os.environ.setdefault("SPARK_LOCAL_IP", "127.0.0.1")
os.environ["PYSPARK_PYTHON"] = sys.executable

from pyspark.sql import SparkSession
from sales import aggregate_sales

spark = (
    SparkSession.builder.master("local[2]").appName("hw5-check")
    .config("spark.ui.enabled", "false")
    .config("spark.sql.shuffle.partitions", "2")
    .config("spark.sql.ansi.enabled", "true")
    .getOrCreate()
)
spark.sparkContext.setLogLevel("ERROR")
try:
    with tempfile.TemporaryDirectory(prefix="hw5-spark-check-") as directory:
        tmp = Path(directory)
        daily = aggregate_sales(spark, str(ROOT / "data/sales.csv"))
        assert dict(daily.dtypes) == {
            "sale_date": "date", "orders": "bigint", "quantity": "bigint", "revenue": "decimal(20,2)"}
        daily.write.mode("overwrite").parquet(str(tmp / "daily_sales"))
        # Read through Parquet, rather than comparing only an in-memory DataFrame.
        result = spark.read.parquet(str(tmp / "daily_sales")).orderBy("sale_date").collect()
        actual = "".join("\t".join(str(row[name]) for name in (
            "sale_date", "orders", "quantity", "revenue")) + "\n" for row in result)
        assert actual == (ROOT / "data/expected.tsv").read_text(), actual
        invalid = tmp / "invalid.csv"
        for name, row in (
            ("empty input", ""),
            ("missing date", ",1,10.00\n"),
            ("negative quantity", "2026-10-18,-1,10.00\n"),
            ("malformed price", "2026-10-18,1,abc\n"),
        ):
            invalid.write_text("sale_date,quantity,unit_price\n" + row)
            try:
                aggregate_sales(spark, str(invalid)).collect()
            except Exception:
                pass
            else:
                raise AssertionError(f"Accepted {name}")
        print("PASS: Spark types, daily totals, Parquet round trip and invalid input rejection")
finally:
    spark.stop()
