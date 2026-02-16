#!/bin/bash
# Blueprint AIO - Extension Auto-Installer
# Location: /app/scripts/install-extensions.sh

set -e

cd /app/www

echo "=== Blueprint Extension Auto-Installer ==="
echo ""

if [ ! -d /app/extensions ]; then
    echo "Extensions directory not found"
    exit 1
fi

# Find .blueprint files
shopt -s nullglob
extensions=(/app/extensions/*.blueprint)
shopt -u nullglob

if [ ${#extensions[@]} -eq 0 ]; then
    echo "No extensions found to install."
    exit 0
fi

echo "Found ${#extensions[@]} extension(s) to install:"
printf '  - %s\n' "${extensions[@]}"
echo ""

# Install each extension
for ext in "${extensions[@]}"; do
    ext_name=$(basename "$ext" .blueprint)
    echo "Installing: ${ext_name}..."

    # Copy to panel directory for Blueprint CLI
    cp "$ext" /app/www/ 2>/dev/null || true

    if blueprint -install "$ext_name" 2>&1; then
        echo "  ✓ ${ext_name} installed successfully"
        mkdir -p /app/extensions/installed
        mv "$ext" /app/extensions/installed/
    else
        echo "  ✗ Failed to install ${ext_name}"
    fi
    echo ""
done

echo "Extension installation complete!"
