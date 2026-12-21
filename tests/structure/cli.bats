#!/usr/bin/env bats
load helper

@test "512 MB of memory by default" { [ "$(inside php -r 'echo ini_get("memory_limit");')" = 512M ]; }
@test "lists the Artisan commands by default" {
  [ "$(docker image inspect --format '{{json .Config.Cmd}}' "$IMAGE")" = '["php","artisan","list"]' ]
}
