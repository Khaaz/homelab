#!/bin/sh
set -eu

sh /scripts/lib/install_dependencies.sh sqlite curl

ENABLED="${BACKUP_ENABLED:-true}"
WEBHOOK_ENV=""
if [ -n "${BACKUP_WEBHOOK_URL:-}" ]; then
  WEBHOOK_ENV="BACKUP_WEBHOOK_URL=${BACKUP_WEBHOOK_URL} "
fi

cat > /etc/crontabs/root <<EOF
# Daily at 03:00 — Home Assistant SQLite DB backup (keep 7)
0 3 * * * BACKUP_ENABLED=${ENABLED} ${WEBHOOK_ENV}BACKUP_ROOT=/mnt/backups /scripts/backup_restore.sh --mode backup --type sqlite --app home-assistant --source /config/home-assistant_v2.db --retention 7
# Daily at 03:10 — Home Assistant .storage tar backup (keep 7)
10 3 * * * BACKUP_ENABLED=${ENABLED} ${WEBHOOK_ENV}BACKUP_ROOT=/mnt/backups /scripts/backup_restore.sh --mode backup --type tar --app home-assistant-storage --source /config/.storage --retention 7
EOF

echo "BACKUP_CRON: Configured home-automation Tier C backup schedule (BACKUP_ENABLED=${ENABLED}, retention=7)."
exec crond -f -l 6
