#!/usr/bin/env bats
load helper

# pool [docker run options]: the FPM configuration after all files are read.
pool() { docker run --rm "$@" "$IMAGE" -tt 2>&1; }
pool_has() { grep -qE -- "(^|[[:space:]])$1\$" <<<"$output" || { echo "missing: $1"; return 1; }; }

@test "the default pool" {
  run pool
  [ "$status" -eq 0 ]
  pool_has 'process_control_timeout = 10s'
  pool_has 'user = laravel'
  pool_has 'group = laravel'
  pool_has 'pm = dynamic'
  pool_has 'pm.max_children = 20'
  pool_has 'pm.start_servers = 4'
  pool_has 'pm.min_spare_servers = 2'
  pool_has 'pm.max_spare_servers = 6'
  pool_has 'pm.max_requests = 500'
  pool_has 'pm.status_path = /fpm-status'
}
@test "every FPM variable changes its setting" {
  run pool -e PHP_FPM_PM=static -e PHP_FPM_MAX_CHILDREN=30 -e PHP_FPM_START_SERVERS=8 \
    -e PHP_FPM_MIN_SPARE_SERVERS=7 -e PHP_FPM_MAX_SPARE_SERVERS=9 \
    -e PHP_FPM_MAX_REQUESTS=11 -e PHP_FPM_PROCESS_CONTROL_TIMEOUT=12s
  pool_has 'pm = static'
  pool_has 'pm.max_children = 30'
  pool_has 'pm.start_servers = 8'
  pool_has 'pm.min_spare_servers = 7'
  pool_has 'pm.max_spare_servers = 9'
  pool_has 'pm.max_requests = 11'
  pool_has 'process_control_timeout = 12s'
}
@test "an invalid value stops the container" {
  run docker run --rm -e PHP_FPM_PM=nonsense "$IMAGE"
  [ "$status" -ne 0 ]
}
@test "256 MB of memory by default" { run settings; has memory_limit 256M; }
@test "stops with SIGQUIT, so requests can finish" {
  [ "$(docker image inspect --format '{{.Config.StopSignal}}' "$IMAGE")" = SIGQUIT ]
}
# healthy [docker run options]: start FPM, wait until it is healthy, keep its log in $logs.
healthy() {
  id=$(docker run -d --read-only --health-interval 1s "$@" "$IMAGE")
  for _ in {1..20}; do
    state=$(docker inspect --format '{{.State.Health.Status}}' "$id")
    [ "$state" != healthy ] || break
    sleep 0.5
  done
  logs=$(docker logs "$id" 2>&1)
  docker rm -f "$id" >/dev/null
  [ "$state" = healthy ] || { echo "$state: $logs"; return 1; }
}

@test "becomes healthy, on a read-only filesystem" {
  healthy
  # Health checks must not fill the log.
  [[ "$logs" != *fpm-ping* ]]
}
@test "preload without an app still starts, also as root" {
  for user in laravel root; do
    healthy --user "$user" -e PHP_OPCACHE_PRELOAD=/usr/local/share/laraoci/preload.php
    [[ "$logs" == *"laraoci: preloaded 0 files, skipped 0"* ]] || { echo "$user: $logs"; return 1; }
  done
}
