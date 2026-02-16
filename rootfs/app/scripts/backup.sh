#!/bin/bash
# Blueprint AIO - Backup Script
# Location: /app/scripts/backup.sh

set -e

BACKUP_DIR="/app/data/backups"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
BACKUP_NAME="blueprint_backup_${TIMESTAMP}"

echo "=== Blueprint AIO Backup ==="
echo "Backup: ${BACKUP_NAME}"
echo ""

# Create backup directory structure
mkdir -p "${BACKUP_DIR}/daily" "${BACKUP_DIR}/weekly" "${BACKUP_DIR}/monthly"

# Determine backup type
DAY_OF_WEEK=$(date +%u)
DAY_OF_MONTH=$(date +%d)

if [ "$DAY_OF_MONTH" = "01" ]; then
    BACKUP_TYPE="monthly"
elif [ "$DAY_OF_WEEK" = "7" ]; then
    BACKUP_TYPE="weekly"
else
    BACKUP_TYPE="daily"
fi

BACKUP_PATH="${BACKUP_DIR}/${BACKUP_TYPE}/${BACKUP_NAME}.tar.gz"

echo "Type: ${BACKUP_TYPE}"
echo "Path: ${BACKUP_PATH}"
echo ""

# Source environment
if [ -f /config/.env ]; then
    set -a
    source /config/.env
    set +a
fi

DB_DATABASE="${DB_DATABASE:-pterodactyl}"
DB_USERNAME="${DB_USERNAME:-pterodactyl}"
DB_PASSWORD="${DB_PASSWORD:-pterodactyl}"

# Create temporary workspace
TMPDIR=$(mktemp -d)
trap "rm -rf ${TMPDIR}" EXIT

# Dump database
echo "Backing up database..."
mysqldump \
    --socket=/var/run/mysqld/mysqld.sock \
    -u "${DB_USERNAME}" \
    -p"${DB_PASSWORD}" \
    "${DB_DATABASE}" \
    > "${TMPDIR}/database.sql" 2>/dev/null

# Copy important files
echo "Backing up application data..."
mkdir -p "${TMPDIR}/backup"
cp -r /app/www/.blueprint "${TMPDIR}/backup/" 2>/dev/null || true
cp /app/www/.env "${TMPDIR}/backup/" 2>/dev/null || true
cp -r /config "${TMPDIR}/backup/config" 2>/dev/null || true
cp -r /app/extensions "${TMPDIR}/backup/extensions" 2>/dev/null || true
mv "${TMPDIR}/database.sql" "${TMPDIR}/backup/"

# Create compressed archive
echo "Creating archive..."
tar -czf "${BACKUP_PATH}" -C "${TMPDIR}" backup/

# Print result
BACKUP_SIZE=$(du -h "${BACKUP_PATH}" | cut -f1)
echo ""
echo "Backup complete!"
echo "Size: ${BACKUP_SIZE}"
echo "Location: ${BACKUP_PATH}"
echo ""

# Cleanup old backups
echo "Cleaning up old backups..."
find "${BACKUP_DIR}/daily" -name "blueprint_backup_*.tar.gz" -mtime +7 -delete 2>/dev/null || true
find "${BACKUP_DIR}/weekly" -name "blueprint_backup_*.tar.gz" -mtime +28 -delete 2>/dev/null || true
find "${BACKUP_DIR}/monthly" -name "blueprint_backup_*.tar.gz" -mtime +90 -delete 2>/dev/null || true

echo "Done!"
