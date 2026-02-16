#!/bin/bash
# Blueprint AIO - Health Check Script
# Location: /app/scripts/healthcheck.sh

set -e

FAILED=0

# Check a service and set FAILED flag on failure
check_service() {
    local service_name=$1
    local check_command=$2

    if eval "$check_command" &>/dev/null; then
        return 0
    else
        FAILED=1
        return 1
    fi
}

# Check MariaDB
check_service "MariaDB" "mysqladmin ping --socket=/var/run/mysqld/mysqld.sock --silent"

# Check Redis
REDIS_AUTH=""
if [ -f /config/.env ]; then
    REDIS_AUTH=$(grep -oP '^REDIS_PASSWORD=\K.*' /config/.env 2>/dev/null || true)
fi
if [ -n "$REDIS_AUTH" ]; then
    check_service "Redis" "redis-cli -a '${REDIS_AUTH}' ping 2>/dev/null | grep -q PONG"
else
    check_service "Redis" "redis-cli ping 2>/dev/null | grep -q PONG"
fi

# Check PHP-FPM socket
check_service "PHP-FPM" "test -S /run/php/php8.3-fpm.sock"

# Check Nginx process
check_service "Nginx" "pgrep -x nginx"

# Check HTTP response
check_service "HTTP" "curl -sf --max-time 5 http://localhost/ -o /dev/null"

if [ $FAILED -eq 1 ]; then
    exit 1
else
    exit 0
fi
