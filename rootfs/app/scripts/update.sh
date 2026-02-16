#!/bin/bash
# Blueprint AIO - Panel & Blueprint Update Script
# Location: /app/scripts/update.sh
# Reference: https://blueprint.zip/docs/getting-started/update-pterodactyl

set -e

echo "=== Blueprint AIO - Panel & Blueprint Update ==="
echo ""

cd /app/www

# Function to re-install Blueprint
install_blueprint() {
    echo "Fetching latest Blueprint release..."
    BLUEPRINT_URL=$(curl -s https://api.github.com/repos/BlueprintFramework/framework/releases/latest \
        | grep 'browser_download_url' \
        | grep 'release.zip' \
        | cut -d '"' -f 4)

    if [ -n "$BLUEPRINT_URL" ]; then
        echo "Downloading Blueprint from: $BLUEPRINT_URL"
        curl -L "$BLUEPRINT_URL" -o /app/www/release.zip

        echo "Extracting Blueprint..."
        unzip -o /app/www/release.zip -d /app/www/
        rm -f /app/www/release.zip

        # Force clean install - remove existing Blueprint data
        # This is required because blueprint.sh aborts if it detects .blueprint folder
        echo "Removing previous Blueprint installation..."
        rm -rf /app/www/.blueprint
        rm -f /usr/local/bin/blueprint

        # Ensure .blueprintrc exists and is correct
        echo 'WEBUSER="abc"; OWNERSHIP="abc:abc"; USERSHELL="/bin/bash";' > /app/www/.blueprintrc

        # Patch blueprint.sh for Docker path (hardcoded FOLDER="/app" -> "/app/www")
        sed -i 's|FOLDER="/app"|FOLDER="/app/www"|g' /app/www/blueprint.sh

        # Install yarn dependencies
        echo "Installing Blueprint dependencies..."
        yarn install 2>/dev/null || true

        # Run Blueprint installation
        echo "Running Blueprint installation script..."
        chmod +x /app/www/blueprint.sh
        export BLUEPRINT__FOLDER="/app/www"
        
        # Run blueprint.sh (standard install mode)
        bash /app/www/blueprint.sh 2>&1 || {
            echo "WARNING: Blueprint installation had issues, it may still work"
        }

        # Re-install extensions since we wiped Blueprint
        if [ -d "/app/extensions/installed" ]; then
            echo "Restoring extensions..."
            # Move installed extensions back to queue
            mv /app/extensions/installed/*.blueprint /app/extensions/ 2>/dev/null || true
            
            # Run the extension installer
            if [ -f "/app/scripts/install-extensions.sh" ]; then
                bash /app/scripts/install-extensions.sh 2>&1 || echo "WARNING: Extension re-installation failed"
            fi
        fi
    else
        echo "WARNING: Could not determine Blueprint download URL. Skipping."
    fi
}

# Get current version from config/app.php
CURRENT_VERSION=$(grep "'version'" /app/www/config/app.php | sed "s/.*'\(.*\)'.*/\1/" 2>/dev/null || echo "unknown")
echo "Current version: ${CURRENT_VERSION}"

# Fetch latest version from GitHub API
echo "Checking for updates..."
LATEST_VERSION=$(curl -s --max-time 10 \
    https://api.github.com/repos/pterodactyl/panel/releases/latest \
    | grep -oP '"tag_name": "\K[^"]+' || echo "")

if [ -z "$LATEST_VERSION" ]; then
    echo "ERROR: Could not determine latest version"
    exit 1
fi

echo "Latest version: ${LATEST_VERSION}"

# Compare versions (strip 'v' prefix from GitHub tag for comparison)
LATEST_STRIPPED="${LATEST_VERSION#v}"
if [ "$CURRENT_VERSION" = "$LATEST_STRIPPED" ] || [ "$CURRENT_VERSION" = "$LATEST_VERSION" ]; then
    echo "Already on latest version!"
    echo ""
    echo "Checking for Blueprint updates only (Re-installing)..."
    install_blueprint
    exit 0
fi

echo ""
echo "Updating from ${CURRENT_VERSION} to ${LATEST_VERSION}..."
echo ""

# Step 1: Backup first
echo "[1/7] Creating pre-update backup..."
/app/scripts/backup.sh

# Step 2: Enter maintenance mode
echo "[2/7] Entering maintenance mode..."
php artisan down

# Step 3: Download and extract latest release
echo "[3/7] Downloading ${LATEST_VERSION}..."
curl -L --max-time 120 \
    "https://github.com/pterodactyl/panel/releases/latest/download/panel.tar.gz" \
    | tar -xzv --strip-components=0 -C /app/www/ 2>&1

# Set correct permissions on cache and storage directories
chmod -R 755 storage/* bootstrap/cache

# Step 4: Update dependencies
echo "[4/7] Installing dependencies..."
composer install --no-dev --optimize-autoloader --no-interaction 2>&1

# Step 5: Run database migrations with seeding
echo "[5/7] Running migrations..."
php artisan migrate --seed --force

# Step 6: Update Blueprint (Re-install strategy)
# The user found that 'blueprint -upgrade' leaves things partially installed.
# We will do a full re-install of Blueprint instead.
echo "[6/7] Updating Blueprint (Re-installing)..."
install_blueprint

# Step 7: Clear and rebuild caches
# Order matters: cache:clear must happen BEFORE config:clear
# because cache:clear needs Redis auth from the cached config
echo "[7/7] Rebuilding caches..."
php artisan cache:clear 2>/dev/null || true
php artisan view:clear 2>/dev/null || true
php artisan route:clear 2>/dev/null || true
php artisan config:clear 2>/dev/null || true

php artisan config:cache 2>/dev/null || true
php artisan view:cache 2>/dev/null || true
php artisan route:cache 2>/dev/null || true

# Fix permissions
chown -R abc:abc /app/www

# Exit maintenance mode
php artisan up

echo ""
echo "Update complete! ${CURRENT_VERSION} → ${LATEST_VERSION}"
