# Blueprint AIO Container - Dockerfile
# All-in-one Pterodactyl Panel with Blueprint Framework
# Multi-stage build for optimal image size

# ============================================================================
# Stage 1: Base System with Dependencies
# ============================================================================
FROM ubuntu:24.04 AS base

ENV DEBIAN_FRONTEND=noninteractive \
    TZ=UTC \
    TERM=dumb

# Install system dependencies
RUN apt-get update && apt-get install -y --no-install-recommends \
    # Core utilities
    curl \
    wget \
    ca-certificates \
    gnupg \
    lsb-release \
    software-properties-common \
    apt-transport-https \
    openssl \
    xz-utils \
    # Process management
    cron \
    logrotate \
    # Web server
    nginx \
    # Database
    mariadb-server \
    mariadb-client \
    # Cache
    redis-server \
    # PHP 8.3 and extensions required by Pterodactyl
    php8.3 \
    php8.3-fpm \
    php8.3-cli \
    php8.3-common \
    php8.3-mysql \
    php8.3-zip \
    php8.3-gd \
    php8.3-mbstring \
    php8.3-curl \
    php8.3-xml \
    php8.3-bcmath \
    php8.3-intl \
    php8.3-redis \
    php8.3-opcache \
    # Development tools
    git \
    unzip \
    zip \
    tar \
    # PHP dependency manager
    composer \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/*

# Install Node.js 22 from NodeSource (Blueprint requires Node >= 20)
RUN mkdir -p /etc/apt/keyrings \
    && curl -fsSL https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key \
    | gpg --dearmor -o /etc/apt/keyrings/nodesource.gpg \
    && echo "deb [signed-by=/etc/apt/keyrings/nodesource.gpg] https://deb.nodesource.com/node_22.x nodistro main" \
    > /etc/apt/sources.list.d/nodesource.list \
    && apt-get update \
    && apt-get install -y nodejs \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# Install yarn globally
RUN npm install -g yarn

# ============================================================================
# Stage 2: Install s6-overlay
# ============================================================================
FROM base AS s6-base

ARG S6_OVERLAY_VERSION=3.1.6.2
ARG TARGETARCH

# Download s6-overlay noarch
ADD https://github.com/just-containers/s6-overlay/releases/download/v${S6_OVERLAY_VERSION}/s6-overlay-noarch.tar.xz /tmp/
RUN tar -C / -Jxpf /tmp/s6-overlay-noarch.tar.xz && rm /tmp/s6-overlay-noarch.tar.xz

# Download architecture-specific s6-overlay binary
RUN case "${TARGETARCH}" in \
    "amd64")  S6_ARCH="x86_64" ;; \
    "arm64")  S6_ARCH="aarch64" ;; \
    *)        echo "Unsupported arch: ${TARGETARCH}" && exit 1 ;; \
    esac && \
    wget -q -O /tmp/s6-overlay-${S6_ARCH}.tar.xz \
    "https://github.com/just-containers/s6-overlay/releases/download/v${S6_OVERLAY_VERSION}/s6-overlay-${S6_ARCH}.tar.xz" && \
    tar -C / -Jxpf /tmp/s6-overlay-${S6_ARCH}.tar.xz && \
    rm /tmp/s6-overlay-${S6_ARCH}.tar.xz

# ============================================================================
# Stage 3: Build Pterodactyl Panel Application
# ============================================================================
FROM s6-base AS app-builder

WORKDIR /build

# Clone Pterodactyl Panel
ARG PANEL_VERSION=v1.11.7
RUN git clone --depth 1 --branch ${PANEL_VERSION} \
    https://github.com/pterodactyl/panel.git /build/panel

# Install PHP dependencies
WORKDIR /build/panel
RUN composer install --no-dev --optimize-autoloader --no-interaction --no-progress

# Install ALL frontend dependencies (devDeps needed for webpack/cross-env build tools)
RUN yarn install --frozen-lockfile 2>/dev/null || yarn install

# Build frontend assets (webpack)
# NODE_OPTIONS needed because Pterodactyl's webpack uses legacy OpenSSL hashing
RUN NODE_OPTIONS=--openssl-legacy-provider yarn run build:production

# Clean up build artifacts (node_modules no longer needed after build)
RUN rm -rf .git tests node_modules .github

# ============================================================================
# Stage 4: Final Runtime Image
# ============================================================================
FROM s6-base AS runtime

LABEL maintainer="Cristea Florian Victor <80767544+retrozenith@users.noreply.github.com>" \
    description="All-in-one Pterodactyl Panel with Blueprint Framework" \
    version="1.0.0" \
    org.opencontainers.image.source="https://github.com/retrozenith/blueprint-aio_docker"

# s6-overlay environment
ENV S6_CMD_WAIT_FOR_SERVICES_MAXTIME=0 \
    S6_BEHAVIOUR_IF_STAGE2_FAILS=2 \
    S6_VERBOSITY=1

# Application environment defaults
ENV PUID=911 \
    PGID=911 \
    TZ=UTC \
    APP_ENV=production \
    APP_DEBUG=false \
    CACHE_DRIVER=redis \
    SESSION_DRIVER=redis \
    QUEUE_CONNECTION=redis

# Create application directory structure
RUN mkdir -p \
    /app/www \
    /app/extensions/installed \
    /app/data/mysql \
    /app/data/redis \
    /app/data/backups/daily \
    /app/data/backups/weekly \
    /app/data/backups/monthly \
    /app/logs/nginx \
    /app/logs/php \
    /app/logs/mariadb \
    /app/logs/redis \
    /app/logs/blueprint \
    /config \
    /defaults \
    /run/php \
    /var/run/mysqld

# Create user/group for running services
RUN groupadd -g 911 abc 2>/dev/null || true && \
    useradd -u 911 -g 911 -d /app -s /bin/bash abc 2>/dev/null || true

# Copy application from builder stage
COPY --from=app-builder /build/panel /app/www

# Copy s6 service definitions and scripts
COPY rootfs/ /

# Copy default configuration files
COPY config/nginx/nginx.conf /defaults/nginx.conf
COPY config/nginx/site.conf /defaults/site.conf
COPY config/php/php.ini /defaults/php.ini
COPY config/php/php-fpm.conf /defaults/php-fpm.conf
COPY config/mariadb/my.cnf /defaults/my.cnf
COPY config/redis/redis.conf /defaults/redis.conf

# Also install configs to their system locations (will be overridden by symlinks at runtime)
COPY config/nginx/nginx.conf /etc/nginx/nginx.conf
COPY config/nginx/site.conf /etc/nginx/sites-available/default
COPY config/php/php-fpm.conf /etc/php/8.3/fpm/pool.d/www.conf

# Remove default nginx site if it exists and create proper symlink
RUN rm -f /etc/nginx/sites-enabled/default && \
    ln -sf /etc/nginx/sites-available/default /etc/nginx/sites-enabled/default

# Make all scripts executable
RUN find /app/scripts -name "*.sh" -exec chmod +x {} \; && \
    find /etc/s6-overlay/s6-rc.d -name "run" -exec chmod +x {} \; && \
    find /etc/s6-overlay/s6-rc.d -name "finish" -exec chmod +x {} \; && \
    find /etc/s6-overlay/s6-rc.d -name "up" -exec chmod +x {} \; && \
    find /etc/s6-overlay/s6-rc.d -name "script" -exec chmod +x {} \;

# Configure MariaDB
RUN rm -rf /var/lib/mysql/* && \
    chown -R mysql:mysql /var/run/mysqld /app/data/mysql /app/logs/mariadb

# Configure Redis
RUN chown -R redis:redis /app/data/redis /app/logs/redis

# Set ownership
RUN chown -R abc:abc /app/www /app/extensions /config /app/logs/nginx /app/logs/php /app/logs/blueprint && \
    chmod -R 775 /app/www/storage /app/www/bootstrap/cache 2>/dev/null || true

# Expose HTTP port
EXPOSE 80 443

# Health check
HEALTHCHECK --interval=30s --timeout=10s --start-period=90s --retries=3 \
    CMD /app/scripts/healthcheck.sh || exit 1

# Persistent volumes
VOLUME ["/config", "/app/data", "/app/extensions", "/app/logs"]

# s6-overlay entrypoint
ENTRYPOINT ["/init"]
