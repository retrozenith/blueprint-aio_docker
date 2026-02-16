#!/bin/bash
# Blueprint AIO - Restore Script
# Location: /app/scripts/restore.sh

set -e

if [ -z "$1" ]; then
    echo "Usage: $0 <backup_file.tar.gz>"
    echo ""
    echo "Available backups:"
    find /app/data/backups -name "*.tar.gz" -type f -printf "%T@ %p\n" 2>/dev/null | sort -rn | head -10 | cut -d' ' -f2-
    exit 1
fi

BACKUP_FILE="$1"

if [ ! -f "$BACKUP_FILE" ]; then
    echo "Error: Backup file not found: $BACKUP_FILE"
    exit 1
fi

echo "=== Blueprint AIO Restore ==="
echo "Restoring from: ${BACKUP_FILE}"
echo ""
echo "WARNING: This will overwrite existing data!"
read -p "Continue? (yes/no): " -r
echo

if [[ ! $REPLY =~ ^[Yy][Ee][Ss]$ ]]; then
    echo "Restore cancelled."
    exit 0
fi

# Put panel in maintenance mode
cd /app/www
php artisan down 2>/dev/null || true

# Extract backup
echo "Extracting backup..."
TMPDIR=$(mktemp -d)
trap "rm -rf ${TMPDIR}" EXIT
tar -xzf "${BACKUP_FILE}" -C "${TMPDIR}"

# Restore database
if [ -f "${TMPDIR}/backup/database.sql" ]; then
    echo "Restoring database..."
    if [ -f /config/.env ]; then
        set -a
        source /config/.env
        set +a
    fi
    DB_DATABASE="${DB_DATABASE:-pterodactyl}"
    DB_USERNAME="${DB_USERNAME:-pterodactyl}"
    DB_PASSWORD="${DB_PASSWORD:-pterodactyl}"

    mysql --socket=/var/run/mysqld/mysqld.sock \
        -u "${DB_USERNAME}" \
        -p"${DB_PASSWORD}" \
        "${DB_DATABASE}" < "${TMPDIR}/backup/database.sql"
    echo "Database restored"
fi

# Restore application data
if [ -d "${TMPDIR}/backup/.blueprint" ]; then
    echo "Restoring Blueprint data..."
    rm -rf /app/www/.blueprint
    cp -r "${TMPDIR}/backup/.blueprint" /app/www/
fi

# Restore configuration
if [ -d "${TMPDIR}/backup/config" ]; then
    echo "Restoring configuration..."
    cp -r "${TMPDIR}/backup/config/"* /config/ 2>/dev/null || true
fi

# Restore extensions
if [ -d "${TMPDIR}/backup/extensions" ]; then
    echo "Restoring extensions..."
    cp -r "${TMPDIR}/backup/extensions/"* /app/extensions/ 2>/dev/null || true
fi

# Fix permissions
echo "Fixing permissions..."
chown -R abc:abc /app/www /app/extensions /config

# Clear caches and exit maintenance
cd /app/www
php artisan config:clear 2>/dev/null || true
php artisan cache:clear 2>/dev/null || true
php artisan view:clear 2>/dev/null || true
php artisan up 2>/dev/null || true

echo ""
echo "Restore complete! Please verify everything is working."
