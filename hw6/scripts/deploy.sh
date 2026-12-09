#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

if (( $# > 1 )) || { (( $# == 1 )) && [[ ! "$1" =~ ^[a-z0-9][a-z0-9._-]{0,49}$ ]]; }; then
  echo 'Использование: deploy.sh [имя_почтового_ящика из строчных a–z, цифр, ., _ и -]' >&2
  exit 2
fi

bash deploy-hadoop.sh
bash deploy-cloudberry.sh "$@"
