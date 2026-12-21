#!/usr/bin/env bash
# Loaded by every smoke test. bin/smoke-test.sh sets PHP_VERSION.
# shellcheck disable=SC2034 # the test files use these
bats_require_minimum_version 1.5.0
load ../unit/helper

P=laraoci-smoke-$PHP_VERSION
APP=/var/www/html
PRELOAD=(-e PHP_OPCACHE_PRELOAD=/usr/local/share/laraoci/preload.php -e PHP_OPCACHE_MEMORY_CONSUMPTION=320)

# What every container of the app needs. The log goes to stderr, not to storage/.
APP_ENV=(
  -e APP_KEY=base64:AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=
  -e SESSION_DRIVER=file -e CACHE_STORE=file -e LOG_CHANNEL=stderr
)

# A read-only filesystem, with the two folders the app writes to as Docker
# volumes, or as empty mounts like a Kubernetes emptyDir.
VOLUMES=(--read-only --tmpfs /tmp -v "$APP/storage" -v "$APP/bootstrap/cache")
EMPTY_MOUNTS=(
  --read-only --tmpfs /tmp
  --tmpfs "$APP/storage:uid=1000,gid=1000" --tmpfs "$APP/bootstrap/cache:uid=1000,gid=1000"
)

# The test app, with things from a developer's machine that must not reach the image.
copy_app() {
  cp -R tests/fixtures/app "$BATS_FILE_TMPDIR/app"
  cp examples/laravel/.dockerignore "$BATS_FILE_TMPDIR/app/"
  (
    cd "$BATS_FILE_TMPDIR/app" || exit 1
    mkdir -p node_modules vendor storage/framework/sessions
    touch .env .env.production auth.json storage/oauth-private.key database/database.sqlite \
      node_modules/junk vendor/junk storage/framework/sessions/junk
  )
}

# build_app <image>: the example, on top of fpm or another local image.
build_app() {
  sed -e "s/:8\.5/:$PHP_VERSION/" -e "s#laraoci/fpm#laraoci/$1#" examples/laravel/Dockerfile \
    | docker build --tag "$P:$1" --file - \
      --build-context "ghcr.io/laraoci/builder:$PHP_VERSION=docker-image://localhost/laraoci/builder:$PHP_VERSION" \
      --build-context "ghcr.io/laraoci/$1:$PHP_VERSION=docker-image://localhost/laraoci/$1:$PHP_VERSION" \
      "$BATS_FILE_TMPDIR/app"
}

clean_up() {
  docker ps -aq --filter "name=^$P-" | xargs -r docker rm -fv >/dev/null
  docker network rm "$P" >/dev/null 2>&1 || true
}

# preloaded <name>: the container's log says it preloaded at least one file.
preloaded() {
  local log
  log=$(docker logs "$P-$1" 2>&1)
  [[ "$log" =~ "laraoci: preloaded "[1-9] ]] || { echo "$log" | tail -n 5; return 1; }
}
