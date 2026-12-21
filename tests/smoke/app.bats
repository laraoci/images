#!/usr/bin/env bats
# Builds examples/laravel with a real Laravel app and runs it.
# bin/smoke-test.sh sets PHP_VERSION.
bats_require_minimum_version 1.5.0
load ../unit/helper

NGINX=nginx:1.30.9-alpine@sha256:83cc137be6094da4a311e2882a048eb15d463ff06250f4c05dd611d27468bdce
P=laraoci-smoke-$PHP_VERSION
APP=/var/www/html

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

setup_file() {
  clean_up
  cp -r tests/fixtures/app "$BATS_FILE_TMPDIR/app"
  cp examples/laravel/.dockerignore "$BATS_FILE_TMPDIR/app/"
  # Things on a developer's machine that must not reach the image.
  cd "$BATS_FILE_TMPDIR/app"
  mkdir -p node_modules vendor storage/framework/sessions
  touch .env .env.production auth.json storage/oauth-private.key database/database.sqlite \
    node_modules/junk vendor/junk storage/framework/sessions/junk
  cd "$REPO"
  build_app fpm
  build_app cli

  docker network create "$P"
  docker create --name "$P-nginx" --network "$P" "$NGINX"
  docker cp tests/smoke/nginx.conf "$P-nginx:/etc/nginx/conf.d/default.conf"
  docker start "$P-nginx"
}
teardown_file() { clean_up; }

# start <name> [docker run options] [-- command]: run the app and wait for FPM.
start() {
  local name=$1 options=(); shift
  while [ $# -gt 0 ] && [ "$1" != -- ]; do options+=("$1"); shift; done
  [ $# -eq 0 ] || shift
  docker run -d --name "$P-$name" --network "$P" \
    -e APP_KEY=base64:AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA= \
    -e SESSION_DRIVER=file -e CACHE_STORE=file -e LOG_CHANNEL=stderr \
    "${options[@]}" "$P:fpm" "$@"
  for _ in {1..60}; do
    if [ "$(ping_fpm "$name")" = pong ]; then return; fi
    sleep 0.5
  done
  docker logs "$P-$name"
  return 1
}
ping_fpm() {
  docker exec -e SCRIPT_NAME=/fpm-ping -e SCRIPT_FILENAME=/fpm-ping -e REQUEST_METHOD=GET \
    "$P-$1" cgi-fcgi -bind -connect 127.0.0.1:9000 2>/dev/null | tail -n 1
}
# get <name> <path>: the page, and the status code on the last line.
get() { docker exec "$P-nginx" curl -sS -w '\n%{http_code}' -H "X-App: $P-$1" "http://localhost$2"; }

# The optional command from the example, one argument per line.
caching_command() { sed -n 's/^# CMD //p' examples/laravel/Dockerfile | jq -r '.[]'; }

@test "the example leaves secrets and junk out of the image" {
  run docker run --rm "$P:fpm" sh -c 'ls -d .env .env.production auth.json storage/oauth-private.key \
    database/database.sqlite node_modules vendor/junk storage/framework/sessions/junk tests 2>/dev/null'
  [ -z "$output" ] || { echo "found: $output"; return 1; }
  docker run --rm "$P:fpm" ls vendor/autoload.php public/build/manifest.json
}
@test "the app can only write to storage and bootstrap/cache" {
  run docker run --rm "$P:fpm" find . -writable ! -type l ! -path './storage*' ! -path './bootstrap/cache*'
  [ -z "$output" ] || { echo "writable: $output"; return 1; }
  docker run --rm "$P:fpm" touch storage/logs/a bootstrap/cache/a
}
@test "cli runs migrations" {
  run docker run --rm -e DB_CONNECTION=sqlite -e DB_DATABASE=/tmp/db.sqlite "$P:cli" \
    sh -c 'touch /tmp/db.sqlite && php artisan migrate --force && php artisan migrate:status'
  [ "$status" -eq 0 ]; [[ "$output" == *"create_users_table"*"Ran"* ]]
}
@test "fpm serves the app behind Nginx" {
  start web -e SMOKE_VALUE=hello
  run get web /
  [ "${lines[-1]}" = 200 ]; [[ "$output" == *"<title>"* ]]
}
@test "a container variable reaches env() in a request" {
  run get web /env
  [ "${lines[0]}" = hello ]
}
@test "a slow request finishes when the container stops" {
  get web /slow > "$BATS_TEST_TMPDIR/slow" &
  sleep 2
  docker stop -t 30 "$P-web"
  wait $!
  [ "$(cat "$BATS_TEST_TMPDIR/slow")" = $'finished\n200' ]
}
@test "read-only with volumes, caching at start" {
  mapfile -t command < <(caching_command)
  [ "${#command[@]}" -eq 3 ]
  start volumes --read-only --tmpfs /tmp -v "$APP/storage" -v "$APP/bootstrap/cache" -- "${command[@]}"
  docker exec "$P-volumes" ls bootstrap/cache/config.php
  run get volumes /
  [ "${lines[-1]}" = 200 ]
}
@test "read-only with empty mounts, caching at start" {
  mapfile -t command < <(caching_command)
  start empty --read-only --tmpfs /tmp --tmpfs "$APP/storage:uid=1000,gid=1000" \
    --tmpfs "$APP/bootstrap/cache:uid=1000,gid=1000" -- "${command[@]}"
  docker exec "$P-empty" ls bootstrap/cache/config.php
  run get empty /
  [ "${lines[-1]}" = 200 ]
}
