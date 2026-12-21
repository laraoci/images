# check=skip=InvalidDefaultArgInFrom
# No defaults for the base on purpose: a build without it must fail.
# Built by bin/build-chain.sh, which reads the arguments from config/images.yml.
ARG BASE_NAME
ARG BASE_DIGEST

FROM ${BASE_NAME}@${BASE_DIGEST} AS assemble

ARG EXTENSIONS
ARG REBUILD_STAMP=""

COPY config/imagemagick/policy.xml /usr/local/share/laraoci/imagemagick-policy.xml
COPY --chmod=0755 bin/add-extension.sh /usr/local/bin/laraoci-add-extension

# REBUILD_STAMP is printed so that a new value runs this step again.
# The last line removes setuid and setgid bits: nothing here needs to become root.
# Upstream keeps its compiler on purpose. "apt-mark auto" lets our script remove it.
RUN --mount=type=bind,from=mlocati/php-extension-installer:2@sha256:584fcc217b94a10187367552f6571cd8680ee4bf22bd752f1087a7d55e35e7de,source=/usr/bin/install-php-extensions,target=/usr/local/bin/install-php-extensions \
    set -eux; \
    echo "rebuild: ${REBUILD_STAMP}"; \
    apt-get update; \
    apt-get -y upgrade; \
    apt-get install -y --no-install-recommends ca-certificates tini; \
    apt-mark auto autoconf dpkg-dev file g++ gcc libc6-dev make pkg-config re2c; \
    laraoci-add-extension ${EXTENSIONS}; \
    groupadd -g 1000 laravel; \
    useradd -u 1000 -g laravel -m -s /bin/sh laravel; \
    install -d -o laravel -g laravel -m 0755 /var/www/html; \
    find / -xdev -type f -perm /6000 -exec chmod a-s {} +

COPY config/php/90-laraoci.ini /usr/local/etc/php/conf.d/
COPY config/php/preload.php /usr/local/share/laraoci/preload.php
COPY --chmod=0755 bin/entrypoint.sh /usr/local/bin/laraoci-entrypoint

# One layer. Deleting the compiler above would otherwise save no download.
FROM scratch

COPY --from=assemble / /

# FROM scratch also drops upstream's settings, so repeat the ones we need.
ARG BASE_NAME
ARG BASE_DIGEST
ARG PHP_VERSION

ENV PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    PHP_VERSION=${PHP_VERSION} \
    PHP_INI_DIR=/usr/local/etc/php \
    PHPIZE_DEPS="autoconf dpkg-dev file g++ gcc libc-dev make pkg-config re2c" \
    PHP_CFLAGS="-fstack-protector-strong -fpic -fpie -O2 -D_LARGEFILE_SOURCE -D_FILE_OFFSET_BITS=64" \
    PHP_CPPFLAGS="-fstack-protector-strong -fpic -fpie -O2 -D_LARGEFILE_SOURCE -D_FILE_OFFSET_BITS=64" \
    PHP_LDFLAGS="-Wl,-O1 -pie" \
    LARAOCI_DEFAULT_BINARY=php \
    MAGICK_THREAD_LIMIT=1 \
    MAGICK_TMPDIR=/tmp

LABEL org.opencontainers.image.title="LaraOCI runtime" \
      org.opencontainers.image.source="https://github.com/laraoci/images" \
      org.opencontainers.image.licenses="MIT" \
      org.opencontainers.image.base.name="docker.io/library/${BASE_NAME}" \
      org.opencontainers.image.base.digest="${BASE_DIGEST}"

WORKDIR /var/www/html

USER laravel

STOPSIGNAL SIGTERM

ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/laraoci-entrypoint"]

CMD ["php", "-v"]
