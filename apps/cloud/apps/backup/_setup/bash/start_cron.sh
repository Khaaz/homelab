#!/bin/sh
set -eu

sh /scripts/lib/install_dependencies.sh mariadb-client postgresql-client curl

ENABLED="${BACKUP_ENABLED:-true}"
WEBHOOK_ENV=""
if [ -n "${BACKUP_WEBHOOK_URL:-}" ]; then
  WEBHOOK_ENV="BACKUP_WEBHOOK_URL=${BACKUP_WEBHOOK_URL} "
fi

cat > /etc/crontabs/root <<EOF
# Daily at 03:00 — Nextcloud MariaDB backup (keep 7)
0 3 * * * BACKUP_ENABLED=${ENABLED} ${WEBHOOK_ENV}BACKUP_ROOT=/mnt/backups DB_HOST=nextcloud-db DB_USER=${MYSQL_USER} DB_PASSWORD=${MYSQL_PASSWORD} /scripts/backup_restore.sh --mode backup --type mariadb --app nextcloud-db --source nextcloud --retention 7
# Daily at 03:15 — Immich PostgreSQL backup (keep 7)
15 3 * * * BACKUP_ENABLED=${ENABLED} ${WEBHOOK_ENV}BACKUP_ROOT=/mnt/backups DB_HOST=immich-db DB_USER=postgres DB_PASSWORD=${IMMICH_DB_PASSWORD} /scripts/backup_restore.sh --mode backup --type postgres --app immich-db --source immich --retention 7
EOF

echo "BACKUP_CRON: Configured cloud Tier C backup schedule (BACKUP_ENABLED=${ENABLED}, retention=7)."
exec crond -f -l 6
