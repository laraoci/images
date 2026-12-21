#!/usr/bin/env bats
load helper

config_of() { docker image inspect --format "$1" "$IMAGE"; }

@test "runs the scheduler by default" {
  [ "$(config_of '{{json .Config.Cmd}}')" = '["php","artisan","schedule:work","--no-interaction"]' ]
}
@test "never preloads" { run ! inside printenv LARAOCI_PRELOAD_FORCE; }
@test "stops with SIGTERM, so running tasks can finish" { [ "$(config_of '{{.Config.StopSignal}}')" = SIGTERM ]; }
@test "512 MB of memory by default" { [ "$(inside php -r 'echo ini_get("memory_limit");')" = 512M ]; }
