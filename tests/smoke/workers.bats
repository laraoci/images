#!/usr/bin/env bats
# Builds examples/laravel on queue and scheduler and runs it. The jobs and
# tasks are in tests/fixtures/app/routes/console.php.
load helper

REDIS=redis:8.12.2-alpine@sha256:7c001f908c1ff6b7cb87fabf75dce17abea4de0f4a4a1e26d94a43a7c2a4ddb2

setup_file() {
  clean_up
  copy_app
  build_app queue
  build_app scheduler

  docker network create "$P"
  docker run -d --name "$P-redis" --network "$P" "$REDIS"
}
teardown_file() { clean_up; }

# worker <image> <name> [docker run options]: run the app on queue or scheduler.
# Each container has its own queue, so a job goes to the worker it was sent from.
worker() {
  local image=$1 name=$2; shift 2
  docker run -d --name "$P-$name" --network "$P" "${APP_ENV[@]}" \
    -e QUEUE_CONNECTION=redis -e REDIS_HOST="$P-redis" -e REDIS_QUEUE="$name" \
    "$@" "$P:$image"
}
# wait_for <name> <line> [times]: wait up to 90 s until the log has the line.
wait_for() {
  for _ in {1..180}; do
    [ "$(docker logs "$P-$1" 2>&1 | grep -cF -- "$2")" -lt "${3:-1}" ] || return 0
    sleep 0.5
  done
  docker logs "$P-$1" 2>&1 | tail -n 20
  return 1
}
count() { docker logs "$P-$1" 2>&1 | grep -cF -- "$2" || true; }
exit_code() { docker inspect --format '{{.State.ExitCode}}' "$P-$1"; }

@test "queue: runs a job, read-only with volumes, with preload" {
  worker queue jobs "${VOLUMES[@]}" "${PRELOAD[@]}"
  docker exec "$P-jobs" php artisan smoke:job 1
  wait_for jobs 'smoke: job finished'
  preloaded jobs
}
@test "queue: a running job finishes when the container stops, read-only with empty mounts" {
  worker queue stop "${EMPTY_MOUNTS[@]}"
  docker exec "$P-stop" php artisan smoke:job 5
  wait_for stop 'smoke: job started'
  docker stop -t 30 "$P-stop"
  [ "$(count stop 'smoke: job finished')" -eq 1 ]
  [ "$(exit_code stop)" -eq 0 ]
}
@test "scheduler: a per-minute task runs once in a minute, read-only with volumes" {
  # The 60 s window starts 5 s before a minute (D31), so wait for that first.
  sleep $(((55 - 10#$(date +%S) + 60) % 60))
  worker scheduler tick "${VOLUMES[@]}" -e SMOKE_TASK=tick
  # The next test stops this one. Starting it now saves a minute.
  worker scheduler task "${EMPTY_MOUNTS[@]}" -e SMOKE_TASK=slow
  sleep 60
  [ "$(count tick 'smoke: tick')" -eq 1 ] || { docker logs "$P-tick"; return 1; }
}
@test "scheduler: a running task finishes when the container stops, read-only with empty mounts" {
  # The task takes 12 s and runs every minute. Stop the second run 2 s in.
  wait_for task 'smoke: task started' 2
  sleep 2
  docker stop -t 30 "$P-task"
  [ "$(count task 'smoke: task finished')" -eq 2 ]
  [ "$(exit_code task)" -eq 0 ]
}
@test "scheduler: an idle container stops within 2 s" {
  start=$(date +%s%N)
  docker stop -t 30 "$P-tick"
  elapsed=$((($(date +%s%N) - start) / 1000000))
  [ "$elapsed" -lt 2000 ] || { echo "took $elapsed ms"; return 1; }
  [ "$(exit_code tick)" -eq 0 ]
}
