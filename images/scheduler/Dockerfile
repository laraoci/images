# check=skip=InvalidDefaultArgInFrom
# Built by bin/build-chain.sh, which passes the parent image.
ARG PARENT

FROM ${PARENT}

LABEL org.opencontainers.image.title="LaraOCI scheduler"

# Laravel 13.18 and later finish running tasks on SIGTERM. Run one replica only.
CMD ["php", "artisan", "schedule:work", "--no-interaction"]
