"""Read preloaded HDFS data and write daily totals for the external Hive table."""
from pyspark.sql import SparkSession, functions as F

INPUT = "hdfs://team-01-nn:8020/user/team/hw5/input/sales.csv"
OUTPUT = "hdfs://team-01-nn:8020/user/team/hw5/daily_sales"


def aggregate_sales(spark, source):
    sales = (
        spark.read.option("header", True).option("mode", "FAILFAST").csv(source)
        .select(
            F.to_date("sale_date").alias("sale_date"),
            F.col("quantity").cast("int").alias("quantity"),
            F.col("unit_price").cast("decimal(10,2)").alias("unit_price"),
        )
    )
    if not sales.take(1):
        raise ValueError("Input contains no sales")
    invalid = sales.where(
        F.col("sale_date").isNull()
        | F.col("quantity").isNull()
        | F.col("unit_price").isNull()
        | (F.col("quantity") <= 0)
        | (F.col("unit_price") < 0)
    )
    if invalid.take(1):
        raise ValueError("Invalid sale date, quantity or unit price")
    return (
        sales.withColumn("amount", F.col("quantity") * F.col("unit_price"))
        .groupBy("sale_date")
        .agg(
            F.count("*").alias("orders"),
            F.sum("quantity").alias("quantity"),
            F.sum("amount").cast("decimal(20,2)").alias("revenue"),
        )
    )


def main():
    spark = (
        SparkSession.builder.appName("hw5-daily-sales")
        .config("spark.sql.ansi.enabled", "true")
        .getOrCreate()
    )
    try:
        if spark.sparkContext.master != "yarn":
            raise RuntimeError("HW5 must run on YARN")
        aggregate_sales(spark, INPUT).write.mode("overwrite").parquet(OUTPUT)
        print(f"Saved daily sales to {OUTPUT}")
    finally:
        spark.stop()


if __name__ == "__main__":
    main()
