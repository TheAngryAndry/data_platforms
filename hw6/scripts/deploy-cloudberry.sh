#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

if (( $# > 1 )); then
  echo 'Использование: deploy-cloudberry.sh [имя_почтового_ящика]' >&2
  exit 2
fi

ssh_opts=(-F "${LOCAL_SSH_CONFIG:-/dev/null}"
  -i "${LOCAL_SSH_KEY:-$HOME/.ssh/id_ed25519_mts_course}"
  -o IdentitiesOnly=yes -o BatchMode=yes -o StrictHostKeyChecking=accept-new
  -o "UserKnownHostsFile=${SSH_KNOWN_HOSTS:-$HOME/.ssh/known_hosts}")

remote_script='set -eu
workdir=$(mktemp -d)
trap '\''rm -rf -- "$workdir"'\'' EXIT
tar -xzf - -C "$workdir"
bash "$workdir/scripts/run.sh"'
if (( $# == 1 )); then
  printf -v mailbox_arg '%q' "$1"
  remote_script+=" $mailbox_arg"
fi

tar -czf - scripts/run.sh sql/load.sql |
  ssh "${ssh_opts[@]}" team01@171.22.73.82 "$remote_script"
