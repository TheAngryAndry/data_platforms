# ДЗ5: Prefect + Spark + YARN

Обработка продаж в потоке Prefect 3.6.4 на кластере ДЗ1–ДЗ4, установка которого включена в эту папку. На edge `team-01-en` должны быть Java 11, Python 3.10–3.14, Hadoop 3.4.2, Spark 3.5.7 и Hive 4.0.0-alpha-2. HDFS, YARN, HiveServer2 и Metastore должны работать; на обоих NodeManager нужен `/usr/bin/python3` одной версии. Установка ДЗ4 выполняется автоматически и подготавливает эти компоненты.

На локальной машине нужны `bash`, `ssh`, `tar` и ключ `~/.ssh/id_ed25519_mts_course`. Пользователь `team` на edge должен иметь `sudo` без пароля и доступ к `/user/team` в HDFS. Адрес edge и пользователь находятся в `cluster.conf`. HDFS и YARN используют существующую конфигурацию `/etc/hadoop/yarn-conf`.

Из корня репозитория:

```bash
./hw5/scripts/deploy.sh
```

Скрипт копирует папку в `~/data-platforms/hw5` на edge, выполняет установку ДЗ1–ДЗ4, проверяет наличие компонентов, устанавливает `python3-venv` и Prefect в отдельное окружение `.venv`. Версии Prefect и совместимого FastAPI закреплены в `requirements.txt`. Затем предварительно загружает `data/sales.csv` в HDFS и запускает поток. Полный запуск рассчитан на чистые серверы. Для другого локального SSH-ключа задайте `LOCAL_SSH_KEY`.

Поток `hw5-daily-sales` находится в `flow.py`. Задачи выполняются последовательно, без кэширования результатов:

1. `check-hdfs-input` подключается к HDFS командой `hdfs dfs -test -s` и проверяет заранее загруженный файл `hdfs://team-01-nn:8020/user/team/hw5/input/sales.csv`. Выводит список работающих NodeManager.
2. `spark-on-yarn` запускает `sales.py` через `spark-submit --master yarn --deploy-mode cluster`. Создаётся SparkSession; driver и два executor работают в контейнерах YARN. Spark читает CSV из HDFS, преобразует дату, количество и цену в `DATE`, `INT`, `DECIMAL(10,2)`, проверяет заполненность и допустимость значений. Рассчитывает стоимость покупки, число продаж, количество товаров и выручку по дням. Результат сохраняется в Parquet в `/user/team/hw5/daily_sales`.
3. `save-hive-table` выполняет `sql/daily-sales.sql` через Beeline: создаёт внешнюю таблицу `hw5.daily_sales` поверх результата Spark. Таблица хранится в общем Hive Metastore из ДЗ4 и доступна другим JDBC-клиентам. Spark не подключается напрямую к Metastore Hive 4.
4. `check-hive-table` читает таблицу через HiveServer2 и сравнивает упорядоченный результат с `data/expected.tsv`. Несовпадение завершает задачу и поток с ошибкой.

При ошибке команды следующие задачи не запускаются; итоговый код возврата ненулевой. `spark.yarn.submit.waitAppCompletion=true` заставляет Prefect дождаться завершения приложения YARN перед созданием таблицы. Driver и каждый executor получают 512 MiB памяти JVM и 384 MiB дополнительно; два executor используют по одному ядру. Это укладывается в ресурсы кластера из ДЗ2/ДЗ4.

Для повторного запуска на edge:

```bash
cd ~/data-platforms/hw5
./scripts/run-flow.sh
# Независимая проверка таблицы:
./scripts/check-table.sh
```

Повторный поток читает уже загруженный CSV и заменяет результат в `/user/team/hw5/daily_sales`. Для повторной загрузки примера отдельно выполните `./scripts/load-data.sh`. Эти два скрипта используют общую блокировку `flock`, чтобы не выполнять загрузку одновременно с потоком на edge. Перезапись результата не транзакционная: запускайте вне активных чтений таблицы. Пример и проверка рассчитаны на фиксированные данные из `data/`.

Ожидаемый результат:

| sale_date | orders | quantity | revenue |
| --- | --- | --- | --- |
| 2026-10-18 | 3 | 15 | 1660.00 |
| 2026-10-19 | 3 | 8 | 890.00 |

`run-flow.sh` включает временный локальный API Prefect; отдельный сервер, worker и учётная запись Prefect Cloud не нужны. История хранится в SQLite в `runtime/prefect/`, полный вывод — в `runtime/flow-*.log`. Успешный запуск заканчивается состоянием `Completed` и сообщением `Table hw5.daily_sales matches data/expected.tsv`. Подход соответствует [запуску flow как Python-функции](https://www.prefect.io/docs/v3/concepts/flows); временный API включён [настройкой Prefect 3.6.4](https://github.com/PrefectHQ/prefect/blob/3.6.4/src/prefect/settings/models/server/ephemeral.py).

Для проверки на edge:

```bash
cd ~/data-platforms/hw5
./scripts/beeline.sh -e 'SHOW TABLES IN hw5; DESCRIBE FORMATTED hw5.daily_sales; SELECT * FROM hw5.daily_sales ORDER BY sale_date;'
source scripts/env.sh
"$HADOOP_HOME/bin/hdfs" dfs -ls /user/team/hw5/daily_sales
"$HADOOP_HOME/bin/yarn" application -list -appStates FINISHED -appTypes SPARK
# Подставьте application_id из журнала потока:
"$HADOOP_HOME/bin/yarn" application -status application_XXXXXXXXXXXXX_XXXX
"$HADOOP_HOME/bin/yarn" logs -applicationId application_XXXXXXXXXXXXX_XXXX
```

В статусе приложения ожидаются `FINISHED` и `SUCCEEDED`. Driver находится в YARN благодаря режиму `cluster`, подробнее — в [документации Spark 3.5.7](https://spark.apache.org/docs/3.5.7/running-on-yarn.html). Веб-интерфейсы кластера доступны через `./hw5/scripts/open-web.sh` с локальной машины.

Локальные проверки без подключения к учебному кластеру:

```bash
cd hw5
python3 -m venv .venv
.venv/bin/python -m pip install -r requirements.txt
.venv/bin/python tests/check.py
# Проверка преобразований настоящим Spark в local[2]; нужны Java 11/17 и Python 3.10/3.11:
.venv/bin/python -m pip install pyspark==3.5.7
JAVA_HOME=/path/to/java .venv/bin/python tests/check-spark.py
```

`check.py` проверяет упаковку для SSH, остановку при ошибке установки и настоящий поток Prefect с подменой только клиентов HDFS/YARN/Spark/Hive. Проверяются повторный запуск, ошибка входа, ошибка Spark, ошибка DDL и несовпадение результата. `check-spark.py` проверяет типы, агрегацию, запись и повторное чтение Parquet, отклонение пустых и некорректных данных. Фактически выполненные проверки и ограничения описаны в [verification.txt](verification.txt).
