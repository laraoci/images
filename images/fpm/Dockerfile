# check=skip=InvalidDefaultArgInFrom
# Built by bin/build-chain.sh, which passes the parent image.
ARG PARENT

FROM ${PARENT}

LABEL org.opencontainers.image.title="LaraOCI fpm"

USER root

RUN set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends libfcgi-bin; \
    rm -rf /var/lib/apt/lists/*

COPY config/php/zz-laraoci.conf /usr/local/etc/php-fpm.d/

USER laravel

ENV LARAOCI_DEFAULT_BINARY=php-fpm

EXPOSE 9000

STOPSIGNAL SIGQUIT

# FPM answers /fpm-ping itself, so this says nothing about the application.
HEALTHCHECK --interval=10s --timeout=3s --start-period=10s \
    CMD SCRIPT_NAME=/fpm-ping SCRIPT_FILENAME=/fpm-ping REQUEST_METHOD=GET \
        cgi-fcgi -bind -connect 127.0.0.1:9000 | grep -q pong

CMD ["php-fpm"]
