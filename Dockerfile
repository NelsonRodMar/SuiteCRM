# syntax=docker/dockerfile:1

# ---------------------------------------------------------------------------
# base: PHP 8.2 + Apache with the extensions SuiteCRM needs.
# bookworm, not trixie: trixie no longer ships libc-client-dev (imap).
# ---------------------------------------------------------------------------
FROM php:8.2-apache-bookworm AS base

RUN apt-get update && apt-get install -y --no-install-recommends \
        unzip openssl \
        libcurl4-openssl-dev libfreetype6-dev libjpeg62-turbo-dev libpng-dev \
        libicu-dev libzip-dev libxml2-dev libldap2-dev \
        libc-client-dev libkrb5-dev \
    && docker-php-ext-configure gd --with-freetype --with-jpeg \
    && docker-php-ext-configure imap --with-kerberos --with-imap-ssl \
    && docker-php-ext-install -j"$(nproc)" \
        gd intl zip mysqli pdo_mysql soap ldap imap bcmath opcache \
    && rm -rf /var/lib/apt/lists/*

COPY --from=composer:2 /usr/bin/composer /usr/bin/composer

RUN a2enmod rewrite headers \
    && sed -ri 's!AllowOverride None!AllowOverride All!g' /etc/apache2/apache2.conf
COPY docker/php/suitecrm.ini /usr/local/etc/php/conf.d/suitecrm.ini

WORKDIR /var/www/html

# ---------------------------------------------------------------------------
# dev: used by docker-compose.yml. Source is bind-mounted over /var/www/html.
# ---------------------------------------------------------------------------
FROM base AS dev

RUN apt-get update && apt-get install -y --no-install-recommends git \
    && rm -rf /var/lib/apt/lists/*

COPY composer.json composer.lock ./
RUN composer install --no-interaction --no-scripts --no-autoloader --prefer-dist
COPY . .
RUN composer dump-autoload --optimize \
    && chown -R www-data:www-data /var/www/html

COPY docker/dev/entrypoint.sh /usr/local/bin/suitecrm-entrypoint
RUN chmod +x /usr/local/bin/suitecrm-entrypoint
ENTRYPOINT ["suitecrm-entrypoint"]
CMD ["apache2-foreground"]

# ---------------------------------------------------------------------------
# langpack: download a language pack and check it against a pinned hash.
# Set LANGPACK_URL to an empty string to build without one.
# ---------------------------------------------------------------------------
FROM base AS langpack
ARG LANGPACK_URL=https://sourceforge.net/projects/suitecrmtranslations/files/fr_FR_SuiteCRM_lang_7.15.zip/download
ARG LANGPACK_SHA256=678ee67ab3735843b9cd3ac1288541a7cc5f3dc14b23d12468c799aa563eb804
RUN mkdir -p /langpack/include /langpack/modules /langpack/install \
    && if [ -n "$LANGPACK_URL" ]; then \
        curl -fsSL -o /tmp/lang.zip "$LANGPACK_URL" \
        && echo "$LANGPACK_SHA256  /tmp/lang.zip" | sha256sum -c - \
        && unzip -q /tmp/lang.zip -d /tmp/lang \
        && cp -R /tmp/lang/include /tmp/lang/modules /tmp/lang/install /langpack/ \
        && rm -rf /tmp/lang /tmp/lang.zip; \
    fi

# ---------------------------------------------------------------------------
# build: production dependencies only (no phpunit, codeception, ...).
# ---------------------------------------------------------------------------
FROM base AS build
COPY composer.json composer.lock ./
RUN composer install --no-dev --no-interaction --no-scripts --no-autoloader --prefer-dist
COPY . .
COPY --from=langpack /langpack/ ./
RUN composer dump-autoload --no-dev --optimize \
    && rm -rf tests build docker Dockerfile* docker-compose*.yml .env* \
        .github .travis.yml codeception.dist.yml codacy.yml .codecov.yml \
        .php_cs.dist phpcs.xml RoboFile.php travis.php.ini install.log \
    && rm -f /usr/bin/composer

# ---------------------------------------------------------------------------
# prod: the default target. Code is owned by root and read-only for Apache;
# only the folders SuiteCRM writes to belong to www-data (see entrypoint).
# ---------------------------------------------------------------------------
FROM base AS prod

RUN a2enmod remoteip \
    && rm /usr/bin/composer
COPY docker/prod/apache.conf /etc/apache2/conf-enabled/zz-suitecrm.conf
COPY docker/prod/php-prod.ini /usr/local/etc/php/conf.d/zz-prod.ini

COPY --from=build --chown=root:root /var/www/html /var/www/html

# Files SuiteCRM rewrites at runtime live in the "state" volume
RUN chown root:root /var/www/html && chmod 755 /var/www/html \
    && ln -sf /var/www/state/config.php config.php \
    && ln -sf /var/www/state/config_override.php config_override.php \
    && ln -sf /var/www/state/oauth/private.key Api/V8/OAuth2/private.key \
    && ln -sf /var/www/state/oauth/public.key Api/V8/OAuth2/public.key

COPY docker/prod/entrypoint.sh /usr/local/bin/suitecrm-entrypoint
COPY docker/prod/silent-install.php docker/prod/post-install.php /usr/local/share/suitecrm/
RUN chmod +x /usr/local/bin/suitecrm-entrypoint

ENTRYPOINT ["suitecrm-entrypoint"]
CMD ["apache2-foreground"]
