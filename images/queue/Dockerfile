# check=skip=InvalidDefaultArgInFrom
# Built by bin/build-chain.sh, which passes the parent image.
ARG PARENT

FROM ${PARENT}

LABEL org.opencontainers.image.title="LaraOCI queue"

# Does nothing until PHP_OPCACHE_PRELOAD names a script.
ENV LARAOCI_PRELOAD_FORCE=1

# --max-time ends the worker every hour, so the container needs a restart policy.
# No --rest: Laravel sleeps that long after every job.
CMD ["php", "artisan", "queue:work", "--no-interaction", "--tries=3", "--max-time=3600"]
