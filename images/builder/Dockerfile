# check=skip=InvalidDefaultArgInFrom
# Built by bin/build-chain.sh, which passes the parent image.
# For build stages only: it brings the compiler back.
ARG PARENT

FROM ${PARENT}

LABEL org.opencontainers.image.title="LaraOCI builder"

USER root

COPY --from=composer:2.11.4@sha256:872f2298b722b665f5f3e6d8589d77fdc37f509da946e6835e59d08b86d0f9d6 /usr/bin/composer /usr/local/bin/composer

# python3 and the compiler are for npm packages that build native code.
RUN --mount=type=bind,from=node:26.15.0-trixie-slim@sha256:d1bc497dd8ceb2b022365a924f667bca16d1cfe64079911ede70f426a8346818,source=/usr/local,target=/mnt/node \
    set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends git python3 unzip $PHPIZE_DEPS; \
    rm -rf /var/lib/apt/lists/*; \
    cp -a /mnt/node/bin/node /mnt/node/bin/npm /mnt/node/bin/npx /usr/local/bin/; \
    cp -a /mnt/node/lib/node_modules /usr/local/lib/; \
    cp -a /mnt/node/include/node /usr/local/include/; \
    install -d -o laravel -g laravel /home/laravel/.composer /home/laravel/.npm

USER laravel

# The last line lets node-gyp use the headers above instead of downloading them.
ENV PHP_MEMORY_LIMIT=512M \
    COMPOSER_HOME=/home/laravel/.composer \
    NPM_CONFIG_CACHE=/home/laravel/.npm \
    npm_package_config_node_gyp_nodedir=/usr/local

CMD ["composer", "--version"]
