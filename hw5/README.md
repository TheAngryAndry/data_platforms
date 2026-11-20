
# ДЗ5: Prefect + Spark + YARN

Папка содержит ДЗ1–ДЗ5 и запускается самостоятельно, без соседних папок. На чистых серверах устанавливаются HDFS, YARN, Hive 4.0.0-alpha-2 с PostgreSQL и Spark 3.5.7. Обработка продаж запускается через Prefect 3.6.4. На edge используются Java 11 и Python 3.10–3.14, на обоих NodeManager нужен `/usr/bin/python3` одной версии.

## Полная установка

На локальной машине нужны `bash`, `ssh`, `tar` и ключ `~/.ssh/id_ed25519_mts_course`. На edge нужны `bash`, `curl`, `ssh`, `scp`, `tar` и ключ `~/.ssh/team_internal`. Пользователь `team` должен иметь доступ к внутренним узлам, `sudo` без пароля и доступ к `/user/team` в HDFS. Параметры подключения находятся в `cluster.conf`.

Из корня репозитория на чистых серверах:

```bash
./hw5/scripts/deploy.sh
```

Скрипт копирует папку в `~/data-platforms/hw5` на edge, выполняет установку ДЗ1–ДЗ4 и проверяет работу компонентов. Затем устанавливает Prefect в отдельное окружение `.venv`, загружает `data/sales.csv` в HDFS и запускает поток. Зависимости закреплены в `requirements.txt`. Для другого локального SSH-ключа задайте `LOCAL_SSH_KEY`.

Полный запуск рассчитан на чистые серверы, повторная установка HDFS остановится при существующей группе `hadoop`. При ошибке команды выполнение прекращается.

## Повторный запуск

На готовом кластере непосредственно на `team-01-en`:

```bash
cd ~/data-platforms/hw5
./scripts/run-flow.sh
# Только проверка таблицы:
./scripts/check-table.sh
```

Поток использует ранее загруженный CSV. Для повторной загрузки данных выполните `./scripts/load-data.sh`. Загрузка и запуск потока используют общую блокировку `flock`. Результат в `/user/team/hw5/daily_sales` перезаписывается, поэтому повторный запуск выполняйте вне активных чтений таблицы.

## Обработка данных

Поток `hw5-daily-sales` описан в `flow.py`. Четыре задачи выполняются последовательно, без кэширования:

1. `check-hdfs-input` проверяет наличие непустого файла `/user/team/hw5/input/sales.csv` в HDFS и выводит список работающих NodeManager.
2. `spark-on-yarn` запускает `sales.py` через `spark-submit --master yarn --deploy-mode cluster`. Driver и два executor работают в контейнерах YARN. Spark приводит дату, количество и цену к `DATE`, `INT` и `DECIMAL(10,2)`, проверяет значения и рассчитывает число продаж, количество товаров и выручку по дням. Результат записывается в Parquet в `/user/team/hw5/daily_sales`.
3. `save-hive-table` выполняет `sql/daily-sales.sql` через Beeline и создает внешнюю таблицу `hw5.daily_sales` в общем Hive Metastore. Spark не подключается напрямую к Metastore Hive 4.
4. `check-hive-table` читает таблицу через HiveServer2 и сравнивает результат с `data/expected.tsv`.

Spark ожидает завершения приложения YARN перед созданием таблицы. При ошибке любой задачи следующие не выполняются, поток завершается с ошибкой.

Ожидаемый результат:

| sale_date | orders | quantity | revenue |
| --- | --- | --- | --- |
| 2026-10-18 | 3 | 15 | 1660.00 |
| 2026-10-19 | 3 | 8 | 890.00 |

Prefect использует временный локальный API и SQLite в `runtime/prefect/`, отдельный сервер и Prefect Cloud не нужны. Журналы сохраняются в `runtime/flow-*.log`. Успешный запуск заканчивается состоянием `Completed` и сообщением `Table hw5.daily_sales matches data/expected.tsv`.

## Проверка

На edge можно проверить таблицу, файлы в HDFS и завершенные приложения YARN:

```bash
cd ~/data-platforms/hw5
./scripts/beeline.sh -e 'SELECT * FROM hw5.daily_sales ORDER BY sale_date'
source scripts/env.sh
"$HADOOP_HOME/bin/hdfs" dfs -ls /user/team/hw5/daily_sales
"$HADOOP_HOME/bin/yarn" application -list -appStates FINISHED -appTypes SPARK
```

Для приложения Spark ожидаются состояния `FINISHED` и `SUCCEEDED`. Веб-интерфейсы кластера доступны через `./hw5/scripts/open-web.sh` с локальной машины.

Локальные тесты без подключения к кластеру:

```bash
cd hw5
python3 -m venv .venv
.venv/bin/python -m pip install -r requirements.txt
.venv/bin/python tests/check.py

# Для проверки преобразований в Spark local[2]:
.venv/bin/python -m pip install pyspark==3.5.7
JAVA_HOME=/path/to/java .venv/bin/python tests/check-spark.py
```

`check.py` проверяет развертывание и выполнение Prefect с подменой команд учебного кластера, включая остановку при ошибках. `check-spark.py` проверяет преобразования, агрегацию, запись Parquet и отклонение некорректных данных. Выполненные проверки и их ограничения описаны в [verification.txt](verification.txt).
