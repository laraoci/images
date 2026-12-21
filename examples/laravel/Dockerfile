# syntax=docker/dockerfile:1

FROM ghcr.io/laraoci/builder:8.5 AS build

# Docker copies files as root, so every COPY here needs --chown.
COPY --chown=laravel:laravel composer.json composer.lock ./
RUN --mount=type=cache,target=/home/laravel/.composer,uid=1000,gid=1000 \
    composer install --no-dev --no-scripts --no-autoloader --prefer-dist --no-interaction

COPY --chown=laravel:laravel package.json package-lock.json .npmrc* ./
RUN --mount=type=cache,target=/home/laravel/.npm,uid=1000,gid=1000 npm ci

COPY --chown=laravel:laravel . .
RUN composer dump-autoload --no-dev --classmap-authoritative \
    && npm run build \
    && rm -rf node_modules

FROM ghcr.io/laraoci/fpm:8.5

USER root

COPY --from=build --chown=root:root /var/www/html /var/www/html

# The app can write to these two folders and cannot change its own code.
RUN chown root:root . && chown -R laravel:laravel storage bootstrap/cache

USER laravel

# Optional: cache the configuration, routes and views when the container starts.
# CMD ["sh", "-c", "mkdir -p storage/logs storage/framework/cache/data storage/framework/sessions storage/framework/views && php artisan config:cache && php artisan route:cache && php artisan view:cache && exec laraoci-entrypoint php-fpm"]
