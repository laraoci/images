#!/usr/bin/env bats
load helper

config_of() { docker image inspect --format "$1" "$IMAGE"; }

@test "runs the queue worker by default" {
  [ "$(config_of '{{json .Config.Cmd}}')" = \
    '["php","artisan","queue:work","--no-interaction","--tries=3","--max-time=3600"]' ]
}
@test "preloads once a script is named" { [ "$(inside printenv LARAOCI_PRELOAD_FORCE)" = 1 ]; }
@test "stops with SIGTERM, so the current job can finish" { [ "$(config_of '{{.Config.StopSignal}}')" = SIGTERM ]; }
@test "has no health check" { [ "$(config_of '{{json .Config.Healthcheck}}')" = null ]; }
@test "512 MB of memory by default" { [ "$(inside php -r 'echo ini_get("memory_limit");')" = 512M ]; }
