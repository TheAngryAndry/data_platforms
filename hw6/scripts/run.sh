#!/usr/bin/env bash
set -eo pipefail

# The cluster script initializes PATH and libpq for non-interactive SSH sessions.
source /usr/cloudberry-db/cloudberry-env.sh
set -u
export LC_ALL=C

cd "$(dirname "$0")/.."
team=$(id -un)
if [[ ! "$team" =~ ^team[0-9]{2}$ ]]; then
  echo 'Запустите скрипт на сервере gpfdist под учетной записью teamNN.' >&2
  exit 2
fi

prefix=$team
if (( $# > 1 )) || { (( $# == 1 )) && [[ ! "$1" =~ ^[a-z0-9][a-z0-9._-]{0,49}$ ]]; }; then
  echo 'Использование: run.sh [имя_почтового_ящика из строчных a–z, цифр, ., _ и -]' >&2
  exit 2
fi
if (( $# == 1 )); then
  prefix+="_$1"
fi

psql_cmd=(psql -X -w -P pager=off -v ON_ERROR_STOP=1 -h team-05-nn -U "$team" -d idp)
identity=$("${psql_cmd[@]}" -Atc 'SELECT current_user, current_database()')
if [[ "$identity" != "$team|idp" ]]; then
  printf 'Неожиданное подключение (current_user|current_database): %s\n' "$identity" >&2
  exit 1
fi
"${psql_cmd[@]}" -c 'SELECT current_user, current_database(), version()'

data_dir="/srv/gpfdist/$team"
exec 9<"$data_dir"
if ! flock -n 9; then
  echo 'Загрузка ДЗ6 для этой команды уже выполняется.' >&2
  exit 1
fi

csv=$(mktemp "$data_dir/${prefix}_taxi.XXXXXXXX.csv")
trap 'rm -f -- "$csv"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
cp /srv/gpfdist/taxi_small.csv "$csv"
# gpfdist reads the shared sample under a separate OS account.
chmod 0644 "$csv"

header='pickup_day,pickup_zone_id,passenger_count,trip_distance,amount_cents,vendor_id,pickup_at,dropoff_at'
IFS= read -r actual_header < "$csv"
if [[ "$actual_header" != "$header" ]]; then
  echo 'Заголовок taxi_small.csv не соответствует схеме внешней таблицы.' >&2
  exit 1
fi
source_rows=$(awk 'END { print NR - 1 }' "$csv")
if (( source_rows < 1 )); then
  echo 'CSV не содержит строк данных.' >&2
  exit 1
fi
source_bytes=$(stat -c %s "$csv")
printf 'CSV: %s bytes, %s data rows (excluding header)\n' "$source_bytes" "$source_rows"

"${psql_cmd[@]}" -f sql/load.sql \
  -v team="$team" -v ext="${prefix}_ext" -v taxi="${prefix}_taxi" -v daily="${prefix}_daily" \
  -v source_rows="$source_rows" -v csv_url="gpfdist://team-05-en:8081/$team/${csv##*/}"

rm -- "$csv"
test ! -e "$csv"
trap - EXIT
printf 'CSV removed: %s\n' "$csv"
