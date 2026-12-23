#!/bin/sh
set -eu

sh /scripts/lib/install_dependencies.sh mariadb-client postgresql-client curl

ENABLED="${BACKUP_ENABLED:-true}"

shell_quote() {
	printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"
}

umask 077
{
	printf 'export BACKUP_ENABLED=%s\n' "$(shell_quote "$ENABLED")"
	printf 'export BACKUP_ROOT=/mnt/backups\n'
	printf 'export MYSQL_USER=%s\n' "$(shell_quote "${MYSQL_USER:?err}")"
	printf 'export MYSQL_PASSWORD=%s\n' "$(shell_quote "${MYSQL_PASSWORD:?err}")"
	printf 'export IMMICH_DB_PASSWORD=%s\n' "$(shell_quote "${IMMICH_DB_PASSWORD:?err}")"
	if [ -n "${BACKUP_WEBHOOK_URL:-}" ]; then
		printf 'export BACKUP_WEBHOOK_URL=%s\n' "$(shell_quote "${BACKUP_WEBHOOK_URL}")"
	fi
} > /etc/backup.env
umask 022

cat > /etc/crontabs/root <<'EOF'
# Daily at 03:00 — Nextcloud MariaDB backup (keep 7)
0 3 * * * . /etc/backup.env && DB_HOST=nextcloud-db DB_USER="$MYSQL_USER" DB_PASSWORD="$MYSQL_PASSWORD" /scripts/backup_restore.sh --mode backup --type mariadb --app nextcloud --source nextcloud --retention 7
# Daily at 03:15 — Immich PostgreSQL backup (keep 7)
15 3 * * * . /etc/backup.env && DB_HOST=immich-db DB_USER=postgres DB_PASSWORD="$IMMICH_DB_PASSWORD" /scripts/backup_restore.sh --mode backup --type postgres --app immich --source immich --retention 7
EOF

echo "BACKUP_CRON: Configured cloud Tier C backup schedule (BACKUP_ENABLED=${ENABLED}, retention=7)."
exec crond -f -l 6
