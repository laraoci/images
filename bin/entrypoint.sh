#!/bin/sh
# Check the settings, choose the binary, hand over to upstream's entrypoint.
# It writes no files, so it works on a read-only filesystem.
set -eu

# PHP only uses a default when a variable is unset. A set but empty one gives
# PHP's own value instead, for example 128M of memory.
empty=
for name in \
  PHP_MEMORY_LIMIT PHP_MAX_EXECUTION_TIME PHP_UPLOAD_MAX_FILESIZE PHP_POST_MAX_SIZE \
  PHP_OPCACHE_ENABLE PHP_OPCACHE_VALIDATE_TIMESTAMPS \
  PHP_OPCACHE_MEMORY_CONSUMPTION PHP_OPCACHE_MAX_ACCELERATED_FILES \
  PHP_FPM_PM PHP_FPM_MAX_CHILDREN PHP_FPM_START_SERVERS PHP_FPM_MIN_SPARE_SERVERS \
  PHP_FPM_MAX_SPARE_SERVERS PHP_FPM_MAX_REQUESTS PHP_FPM_PROCESS_CONTROL_TIMEOUT \
  MAGICK_THREAD_LIMIT MAGICK_TMPDIR COMPOSER_HOME NPM_CONFIG_CACHE
do
  eval "value=\${$name-unset}"
  [ -n "$value" ] || empty="$empty $name"
done
if [ -n "$empty" ]; then
  echo "laraoci: set but empty:$empty. Give a value, or remove the variable to use the default." >&2
  exit 1
fi

# "docker run <image> -v" means "php -v". Upstream would start php-fpm instead.
case ${1-} in
  -*) set -- "${LARAOCI_DEFAULT_BINARY:-php}" "$@" ;;
esac

# Preload only in the long-lived process: php-fpm always, php when the image
# asks for it. On the command line, child processes and "docker exec" do not
# preload. preload_user only matters when PHP runs as root.
if [ -n "${PHP_OPCACHE_PRELOAD-}" ]; then
  case ${1-}:${LARAOCI_PRELOAD_FORCE-} in
    php-fpm:* | php:1)
      binary=$1
      shift
      set -- "$binary" -d "opcache.preload=$PHP_OPCACHE_PRELOAD" -d opcache.preload_user=laravel "$@"
      ;;
  esac
fi

exec docker-php-entrypoint "$@"
