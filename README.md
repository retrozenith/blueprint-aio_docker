# Blueprint AIO

All-in-one Docker container for **Pterodactyl Panel** with **Blueprint Framework**. Everything included — Nginx, PHP-FPM, MariaDB, Redis — in a single container, designed for Unraid.

## Features

- 🦕 **Pterodactyl Panel** v1.11.7 (pre-installed)
- 🎨 **Blueprint Framework** (auto-installed on first run)
- 🗄️ **MariaDB** database (internal, no external DB needed)
- ⚡ **Redis** cache (internal)
- 🌐 **Nginx** web server with PHP 8.3
- 📦 **Auto-install extensions** — drop `.blueprint` files into the extensions folder
- 💾 **Automatic backups** with daily/weekly/monthly rotation
- ❤️ **Health checks** built-in
- 🔒 **Security hardened** — non-root services, localhost-only DB/Redis

## Quick Start

### Docker Run

```bash
docker run -d \
  --name blueprint-aio \
  -p 8080:80 \
  -v blueprint-config:/config \
  -v blueprint-data:/app/data \
  -v blueprint-extensions:/app/extensions \
  -v blueprint-logs:/app/logs \
  -e APP_URL=http://localhost:8080 \
  -e ADMIN_EMAIL=admin@example.com \
  -e ADMIN_PASSWORD=YourSecurePassword123! \
  ghcr.io/retrozenith/blueprint-aio_docker:latest
```

### Docker Compose

```bash
git clone https://github.com/retrozenith/blueprint-aio_docker.git
cd blueprint-aio_docker
docker-compose up -d
```

Wait ~90 seconds for first-time initialization, then access the panel at your `APP_URL`.

## Environment Variables

### Required

| Variable         | Description                | Default                 |
| ---------------- | -------------------------- | ----------------------- |
| `APP_URL`        | Full URL to your panel     | `http://localhost:8080` |
| `ADMIN_EMAIL`    | Admin email (first run)    | `admin@example.com`     |
| `ADMIN_PASSWORD` | Admin password (first run) | —                       |

### Optional

| Variable            | Description                         | Default        |
| ------------------- | ----------------------------------- | -------------- |
| `APP_TIMEZONE`      | Timezone (e.g., `America/New_York`) | `UTC`          |
| `ADMIN_USERNAME`    | Admin username                      | `admin`        |
| `ADMIN_FIRSTNAME`   | Admin first name                    | `Admin`        |
| `ADMIN_LASTNAME`    | Admin last name                     | `User`         |
| `DB_DATABASE`       | Database name                       | `pterodactyl`  |
| `DB_USERNAME`       | Database user                       | `pterodactyl`  |
| `DB_PASSWORD`       | Database password                   | Auto-generated |
| `REDIS_PASSWORD`    | Redis password                      | Auto-generated |
| `PUID`              | User ID for file ownership          | `911`          |
| `PGID`              | Group ID for file ownership         | `911`          |
| `BACKUP_ENABLED`    | Enable automatic backups            | `true`         |
| `BACKUP_SCHEDULE`   | Backup cron schedule                | `0 2 * * *`    |
| `AUTO_UPDATE_PANEL` | Auto-update panel                   | `false`        |
| `APP_DEBUG`         | Enable debug mode                   | `false`        |

## Volume Mappings

| Container Path    | Purpose                                          |
| ----------------- | ------------------------------------------------ |
| `/config`         | Configuration files (nginx, PHP, MariaDB, Redis) |
| `/app/data`       | Database files, Redis persistence, backups       |
| `/app/extensions` | Blueprint extension uploads                      |
| `/app/logs`       | All service logs                                 |

## Installing Extensions

1. Download `.blueprint` files from [blueprint.zip/browse](https://blueprint.zip/browse)
2. Copy them to your extensions volume
3. Restart the container — extensions auto-install on startup
4. Or install manually:
   ```bash
   docker exec -it blueprint-aio blueprint -install extension-name
   ```

## Backup & Restore

### Automatic Backups

Backups run according to `BACKUP_SCHEDULE` and are stored in `/app/data/backups/`:
- **Daily**: kept 7 days
- **Weekly**: kept 4 weeks
- **Monthly**: kept 3 months

### Manual Backup

```bash
docker exec -it blueprint-aio /app/scripts/backup.sh
```

### Restore

```bash
docker exec -it blueprint-aio /app/scripts/restore.sh /app/data/backups/daily/blueprint_backup_YYYYMMDD_HHMMSS.tar.gz
```

## Updating the Panel

```bash
docker exec -it blueprint-aio /app/scripts/update.sh
```

This will: create a backup → download latest release → run migrations → clear caches.

## Service Architecture

```
┌──────────────────────────────────────────┐
│        s6-overlay v3 (init system)       │
├──────────────────────────────────────────┤
│  init-config (oneshot)                   │
│       ↓                                  │
│  MariaDB (longrun)                       │
│       ↓                                  │
│  init-database (oneshot)                 │
│       ↓                                  │
│  Redis (longrun)    PHP-FPM (longrun)    │
│                         ↓                │
│                    Nginx (longrun)        │
│                         ↓                │
│              blueprint-init (oneshot)     │
└──────────────────────────────────────────┘
```

## Troubleshooting

**Container won't start:**
```bash
docker logs blueprint-aio
```

**Can't login:**
```bash
docker exec -it blueprint-aio php /app/www/artisan p:user:make
```

**Check service health:**
```bash
docker exec -it blueprint-aio /app/scripts/healthcheck.sh
```

**View specific logs:**
```bash
docker exec -it blueprint-aio tail -f /app/logs/nginx/error.log
docker exec -it blueprint-aio tail -f /app/logs/mariadb/error.log
docker exec -it blueprint-aio tail -f /app/logs/php/error.log
```

## Building from Source

```bash
# Single architecture
docker build -t blueprint-aio:latest .

# Multi-architecture
docker buildx build \
  --platform linux/amd64,linux/arm64 \
  -t ghcr.io/retrozenith/blueprint-aio_docker:latest \
  --push .
```

## License

MIT — See [LICENSE](LICENSE) for details.
