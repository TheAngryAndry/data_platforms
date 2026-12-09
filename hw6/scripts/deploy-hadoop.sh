#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
source ./cluster.conf
if (( $# != 0 )); then
  echo 'Usage: deploy-hadoop.sh' >&2
  exit 1
fi
ssh_opts=(-F "${LOCAL_SSH_CONFIG:-/dev/null}" -i "${LOCAL_SSH_KEY:-$HOME/.ssh/id_ed25519_mts_course}"
  -o BatchMode=yes -o StrictHostKeyChecking=accept-new
  -o "UserKnownHostsFile=${SSH_KNOWN_HOSTS:-$HOME/.ssh/known_hosts}")
edge="$SSH_USER@$EDGE_PUBLIC_IP"

tar -czf - cluster.conf requirements.txt flow.py sales.py sales-partitioned.py config systemd nginx scripts data sql README.md |
  ssh "${ssh_opts[@]}" "$edge" 'mkdir -p ~/data-platforms/hw6; tar -xzf - -C ~/data-platforms/hw6'
ssh "${ssh_opts[@]}" "$edge" 'bash ~/data-platforms/hw6/scripts/deploy-hdfs-edge.sh'
ssh "${ssh_opts[@]}" "$edge" 'bash ~/data-platforms/hw6/scripts/deploy-yarn-edge.sh'
ssh "${ssh_opts[@]}" "$edge" 'bash ~/data-platforms/hw6/scripts/deploy-hive-edge.sh'
ssh "${ssh_opts[@]}" "$edge" \
  'cd ~/data-platforms/hw6 && sudo bash scripts/install-spark.sh && bash scripts/run-partitioned-sales.sh'
ssh "${ssh_opts[@]}" "$edge" \
  'cd ~/data-platforms/hw6 && bash scripts/install-prefect.sh && bash scripts/load-data.sh && bash scripts/run-flow.sh'
