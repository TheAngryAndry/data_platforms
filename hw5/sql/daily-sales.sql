CREATE DATABASE IF NOT EXISTS hw5;
CREATE EXTERNAL TABLE IF NOT EXISTS hw5.daily_sales (
  sale_date DATE,
  orders BIGINT,
  quantity BIGINT,
  revenue DECIMAL(20,2)
)
STORED AS PARQUET
LOCATION '/user/team/hw5/daily_sales';
