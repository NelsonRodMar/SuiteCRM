#!/bin/sh
set -e

cd /var/www/html

# With the source bind-mounted, vendor/ comes from the host: install it if missing
if [ ! -f vendor/autoload.php ]; then
    echo "vendor/ missing: running composer install"
    composer install --no-interaction --prefer-dist
fi

# Keys for the V8 JSON API (OAuth2)
KEY_DIR=Api/V8/OAuth2
if [ ! -f "$KEY_DIR/private.key" ]; then
    echo "Generating OAuth2 keys for the V8 API"
    openssl genrsa -out "$KEY_DIR/private.key" 2048
    openssl rsa -in "$KEY_DIR/private.key" -pubout -out "$KEY_DIR/public.key"
fi
chmod 600 "$KEY_DIR/private.key" "$KEY_DIR/public.key"
chown www-data:www-data "$KEY_DIR/private.key" "$KEY_DIR/public.key"

# Folders the installer and the app write to
mkdir -p cache custom upload
chown -R www-data:www-data cache custom modules upload themes data 2>/dev/null || true
[ -f config.php ] && chown www-data:www-data config.php
[ -f config_override.php ] && chown www-data:www-data config_override.php
chown www-data:www-data . 2>/dev/null || true

exec docker-php-entrypoint "$@"
