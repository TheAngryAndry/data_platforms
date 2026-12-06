# Платформы данных

Домашние задания по курсу «Платформы данных». Код и конфигурации предназначены для учебного кластера `team-01`

Папки `hw1`–`hw5` содержат отдельные комплекты ДЗ1–ДЗN и не требуют соседних папок.

Внутри: `config/` — конфигурации, `scripts/` — установка и запуск, `systemd/` — службы; `data/` и `sql/` — данные и запросы. `scripts/deploy.sh` выполняет все этапы своего комплекта.

Установка нужного комплекта на чистые серверы из корня репозитория:
```bash
bash hw1/scripts/deploy.sh  # ДЗ1
bash hw2/scripts/deploy.sh  # ДЗ1–ДЗ2
bash hw3/scripts/deploy.sh  # ДЗ1–ДЗ3
bash hw4/scripts/deploy.sh  # ДЗ1–ДЗ4
bash hw5/scripts/deploy.sh  # ДЗ1–ДЗ5
```

[ДЗ6](hw6/README.md) выполняется на готовом кластере Apache Cloudberry. Запуск из корня репозитория:

```bash
bash hw6/scripts/deploy.sh
```
