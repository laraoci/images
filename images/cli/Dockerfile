# check=skip=InvalidDefaultArgInFrom
# Built by bin/build-chain.sh, which passes the parent image.
ARG PARENT

FROM ${PARENT}

LABEL org.opencontainers.image.title="LaraOCI cli"

ENV PHP_MEMORY_LIMIT=512M

CMD ["php", "artisan", "list"]
