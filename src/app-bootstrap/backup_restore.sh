#!/bin/sh
set -eu

## Prerequisites
get_script_dir() {
	local script_dir
	script_dir=$(dirname "$(realpath "$0")")
	echo "$script_dir"
}
SCRIPT_DIR=$(get_script_dir)

## Usage
usage() {
	echo "Usage: $0 --mode <backup|restore> --type <sqlite|mariadb|postgres|tar> --app <name> --source <path-or-db> [--retention <N>]"
	echo "  ENV:"
	echo "    BACKUP_ENABLED     Must be 'true' to run (default: false)"
	echo "    BACKUP_ROOT        Base backup directory (default: /mnt/backups)"
	echo "    BACKUP_WEBHOOK_URL Optional webhook URL notified after successful backup"
	echo "    DB_HOST            Database host (for mariadb/postgres)"
	echo "    DB_PORT            Database port (optional)"
	echo "    DB_USER            Database user (for mariadb/postgres)"
	echo "    DB_PASSWORD        Database password (for mariadb/postgres)"
	exit 1
}

MODE=""
TYPE=""
APP=""
SOURCE=""
RETENTION="4"

while [ $# -gt 0 ]; do
	case "$1" in
		--mode)
			MODE="${2:-}"
			shift 2
			;;
		--type)
			TYPE="${2:-}"
			shift 2
			;;
		--app)
			APP="${2:-}"
			shift 2
			;;
		--source)
			SOURCE="${2:-}"
			shift 2
			;;
		--retention)
			RETENTION="${2:-4}"
			shift 2
			;;
		--help|-h)
			usage
			;;
		*)
			echo "ERROR: Unknown argument: $1" >&2
			usage
			;;
	esac
done

BACKUP_ENABLED="${BACKUP_ENABLED:-false}"
if [ "$BACKUP_ENABLED" != "true" ]; then
	echo "INFO: BACKUP_ENABLED=$BACKUP_ENABLED (!= true); skipping $MODE for ${APP:-unknown}."
	exit 0
fi

if [ -z "$MODE" ] || [ -z "$TYPE" ] || [ -z "$APP" ] || [ -z "$SOURCE" ]; then
	echo "ERROR: --mode, --type, --app, and --source are all required." >&2
	usage
fi

case "$MODE" in
	backup|restore) ;;
	*) echo "ERROR: Invalid --mode '$MODE' (expected backup|restore)." >&2; exit 1 ;;
esac

case "$TYPE" in
	sqlite|mariadb|postgres|tar) ;;
	*) echo "ERROR: Invalid --type '$TYPE' (expected sqlite|mariadb|postgres|tar)." >&2; exit 1 ;;
esac

BACKUP_ROOT="${BACKUP_ROOT:-/mnt/backups}"
BACKUP_DIR="$BACKUP_ROOT/$APP"
TIMESTAMP=$(date -u +"%Y%m%dT%H%M%SZ")

ensure_tool() {
	local cmd="$1"
	local pkg="${2:-$1}"
	if ! command -v "$cmd" >/dev/null 2>&1; then
		sh "$SCRIPT_DIR/lib/install_dependencies.sh" "$pkg"
	fi
}

prune_old_backups() {
	local pattern="$1"
	local keep="$2"
	local count=0
	for f in $(ls -1t "$BACKUP_DIR"/$pattern 2>/dev/null || true); do
		count=$((count + 1))
		if [ "$count" -gt "$keep" ]; then
			rm -f "$f"
		fi
	done
}

find_latest_backup() {
	local ext="$1"
	if [ -f "$BACKUP_DIR/latest.$ext" ]; then
		echo "$BACKUP_DIR/latest.$ext"
		return 0
	fi
	ls -1t "$BACKUP_DIR"/*."$ext" 2>/dev/null | head -n 1 || true
}

send_webhook() {
	local artifact="$1"
	local url="${BACKUP_WEBHOOK_URL:-}"
	[ -z "$url" ] && return 0

	ensure_tool curl
	local payload
	payload="{\"content\":\"[backup] ${APP} (${TYPE}) succeeded -> $(basename "$artifact")\"}"
	if ! curl -fsS -X POST -H "Content-Type: application/json" -d "$payload" "$url" >/dev/null 2>&1; then
		echo "WARN: Backup webhook notification failed for ${APP}." >&2
	fi
}

do_backup() {
	mkdir -p "$BACKUP_DIR"
	local dest=""
	case "$TYPE" in
		sqlite)
			if [ ! -f "$SOURCE" ]; then
				echo "WARN: SQLite source '$SOURCE' not found; skipping backup."
				return 0
			fi
			ensure_tool sqlite3 sqlite
			dest="$BACKUP_DIR/${APP}_${TIMESTAMP}.sqlite"
			local tmp="${dest}.tmp"
			sqlite3 "$SOURCE" ".backup '$tmp'"
			mv -f "$tmp" "$dest"
			ln -sf "$(basename "$dest")" "$BACKUP_DIR/latest.sqlite"
			prune_old_backups "${APP}_*.sqlite" "$RETENTION"
			echo "OK: SQLite backup written to $dest"
			;;
		mariadb)
			local dump_bin="mariadb-dump"
			command -v "$dump_bin" >/dev/null 2>&1 || dump_bin="mysqldump"
			command -v "$dump_bin" >/dev/null 2>&1 || { echo "ERROR: mariadb-dump/mysqldump not found." >&2; exit 1; }
			dest="$BACKUP_DIR/${APP}_${TIMESTAMP}.sql.gz"
			local tmp="${dest}.tmp"
			MYSQL_PWD="${DB_PASSWORD:-}" "$dump_bin" \
				-h "${DB_HOST:?err}" \
				-P "${DB_PORT:-3306}" \
				-u "${DB_USER:?err}" \
				--single-transaction --quick "$SOURCE" | gzip -c > "$tmp"
			mv -f "$tmp" "$dest"
			ln -sf "$(basename "$dest")" "$BACKUP_DIR/latest.sql.gz"
			prune_old_backups "${APP}_*.sql.gz" "$RETENTION"
			echo "OK: MariaDB backup written to $dest"
			;;
		postgres)
			command -v pg_dump >/dev/null 2>&1 || { echo "ERROR: pg_dump not found." >&2; exit 1; }
			dest="$BACKUP_DIR/${APP}_${TIMESTAMP}.dump.gz"
			local tmp="${dest}.tmp"
			PGPASSWORD="${DB_PASSWORD:-}" pg_dump \
				-h "${DB_HOST:?err}" \
				-p "${DB_PORT:-5432}" \
				-U "${DB_USER:?err}" \
				--clean --if-exists "$SOURCE" | gzip -c > "$tmp"
			mv -f "$tmp" "$dest"
			ln -sf "$(basename "$dest")" "$BACKUP_DIR/latest.dump.gz"
			prune_old_backups "${APP}_*.dump.gz" "$RETENTION"
			echo "OK: PostgreSQL backup written to $dest"
			;;
		tar)
			if [ ! -d "$SOURCE" ]; then
				echo "WARN: Directory '$SOURCE' not found; skipping backup."
				return 0
			fi
			dest="$BACKUP_DIR/${APP}_${TIMESTAMP}.tar.gz"
			local tmp="${dest}.tmp"
			tar -czf "$tmp" -C "$(dirname "$SOURCE")" "$(basename "$SOURCE")"
			mv -f "$tmp" "$dest"
			ln -sf "$(basename "$dest")" "$BACKUP_DIR/latest.tar.gz"
			prune_old_backups "${APP}_*.tar.gz" "$RETENTION"
			echo "OK: Tar backup written to $dest"
			;;
	esac
	send_webhook "$dest"
}

do_restore() {
	if [ ! -d "$BACKUP_DIR" ]; then
		echo "INFO: No backup directory at $BACKUP_DIR; skipping restore for $APP."
		return 0
	fi

	case "$TYPE" in
		sqlite)
			if [ -f "$SOURCE" ] && [ -s "$SOURCE" ]; then
				echo "INFO: Target '$SOURCE' already exists; skipping restore."
				return 0
			fi
			local latest
			latest=$(find_latest_backup "sqlite")
			if [ -z "$latest" ] || [ ! -f "$latest" ]; then
				echo "INFO: No SQLite backup found in $BACKUP_DIR; skipping restore."
				return 0
			fi
			ensure_tool sqlite3 sqlite
			mkdir -p "$(dirname "$SOURCE")"
			local tmp="${SOURCE}.restore.tmp"
			cp "$latest" "$tmp"
			if ! sqlite3 "$tmp" "PRAGMA integrity_check;" | grep -qx "ok"; then
				rm -f "$tmp"
				echo "ERROR: Restored SQLite backup '$latest' failed integrity check!" >&2
				exit 1
			fi
			mv -f "$tmp" "$SOURCE"
			if [ -n "${PUID:-}" ] && [ -n "${PGID:-}" ]; then
				chown "${PUID}:${PGID}" "$SOURCE"
			fi
			echo "OK: Restored SQLite backup '$latest' -> '$SOURCE'"
			;;
		mariadb)
			local cli_bin="mariadb"
			command -v "$cli_bin" >/dev/null 2>&1 || cli_bin="mysql"
			command -v "$cli_bin" >/dev/null 2>&1 || { echo "ERROR: mariadb/mysql client not found." >&2; exit 1; }
			local tables
			tables=$(MYSQL_PWD="${DB_PASSWORD:-}" "$cli_bin" -N -B -h "${DB_HOST:?err}" -P "${DB_PORT:-3306}" -u "${DB_USER:?err}" -e "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='${SOURCE}';" 2>/dev/null || echo "0")
			if [ "$tables" != "0" ]; then
				echo "INFO: MariaDB database '$SOURCE' already has tables ($tables); skipping restore."
				return 0
			fi
			local latest
			latest=$(find_latest_backup "sql.gz")
			if [ -z "$latest" ] || [ ! -f "$latest" ]; then
				echo "INFO: No MariaDB backup found in $BACKUP_DIR; skipping restore."
				return 0
			fi
			gzip -dc "$latest" | MYSQL_PWD="${DB_PASSWORD:-}" "$cli_bin" -h "${DB_HOST:?err}" -P "${DB_PORT:-3306}" -u "${DB_USER:?err}" "$SOURCE"
			echo "OK: Restored MariaDB backup '$latest' -> '$SOURCE'"
			;;
		postgres)
			command -v psql >/dev/null 2>&1 || { echo "ERROR: psql not found." >&2; exit 1; }
			local tables
			tables=$(PGPASSWORD="${DB_PASSWORD:-}" psql -tAc "SELECT count(*) FROM information_schema.tables WHERE table_schema='public';" -h "${DB_HOST:?err}" -p "${DB_PORT:-5432}" -U "${DB_USER:?err}" -d "$SOURCE" 2>/dev/null || echo "0")
			if [ "$tables" != "0" ]; then
				echo "INFO: PostgreSQL database '$SOURCE' already has tables ($tables); skipping restore."
				return 0
			fi
			local latest
			latest=$(find_latest_backup "dump.gz")
			if [ -z "$latest" ] || [ ! -f "$latest" ]; then
				echo "INFO: No PostgreSQL backup found in $BACKUP_DIR; skipping restore."
				return 0
			fi
			gzip -dc "$latest" | PGPASSWORD="${DB_PASSWORD:-}" psql -v ON_ERROR_STOP=1 -h "${DB_HOST:?err}" -p "${DB_PORT:-5432}" -U "${DB_USER:?err}" -d "$SOURCE"
			echo "OK: Restored PostgreSQL backup '$latest' -> '$SOURCE'"
			;;
		tar)
			if [ -d "$SOURCE" ] && [ -n "$(ls -A "$SOURCE" 2>/dev/null || true)" ]; then
				echo "INFO: Target directory '$SOURCE' is non-empty; skipping restore."
				return 0
			fi
			local latest
			latest=$(find_latest_backup "tar.gz")
			if [ -z "$latest" ] || [ ! -f "$latest" ]; then
				echo "INFO: No tar backup found in $BACKUP_DIR; skipping restore."
				return 0
			fi
			mkdir -p "$(dirname "$SOURCE")"
			tar -xzf "$latest" -C "$(dirname "$SOURCE")"
			if [ -n "${PUID:-}" ] && [ -n "${PGID:-}" ]; then
				chown -R "${PUID}:${PGID}" "$SOURCE"
			fi
			echo "OK: Restored tar backup '$latest' -> '$SOURCE'"
			;;
	esac
}

case "$MODE" in
	backup) do_backup ;;
	restore) do_restore ;;
esac
