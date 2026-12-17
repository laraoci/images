#!/usr/bin/env bats
load helper

setup() {
  # A fake docker: "save" prints 3 MB that cannot be compressed, the rest prints its arguments.
  mkdir "$BATS_TEST_TMPDIR/stub"
  cat > "$BATS_TEST_TMPDIR/stub/docker" <<'STUB'
#!/bin/sh
if [ "$1" = save ]; then head -c 3000000 /dev/urandom; else echo "$@"; fi
STUB
  chmod +x "$BATS_TEST_TMPDIR/stub/docker"
  PATH="$BATS_TEST_TMPDIR/stub:$PATH"
}

@test "runtime gets its base and extensions from the config" {
  config_with '.php["8.4"].base = "php:8.4.99-fpm-trixie@sha256:abc" | .extensions.core = ["gd", "zip"]'
  run bin/build-chain.sh runtime 8.4
  [ "$status" -eq 0 ]; [ "${#lines[@]}" -eq 1 ]
  [[ "$output" == *"BASE_NAME=php:8.4.99-fpm-trixie "* ]]
  [[ "$output" == *"BASE_DIGEST=sha256:abc "* ]]
  [[ "$output" == *"PHP_VERSION=8.4.99 "* ]]
  [[ "$output" == *"EXTENSIONS=gd zip "* ]]
  [[ "$output" == *"--tag localhost/laraoci/runtime:8.4 "* ]]
}
@test "parents are built first" {
  run bin/build-chain.sh queue 8.5
  [ "${#lines[@]}" -eq 3 ]
  [[ "${lines[0]}" == *"images/runtime/Dockerfile"* ]]
  [[ "${lines[1]}" == *"PARENT=localhost/laraoci/runtime:8.5 "*"images/cli/Dockerfile"* ]]
  [[ "${lines[2]}" == *"PARENT=localhost/laraoci/cli:8.5 "*"images/queue/Dockerfile"* ]]
}
@test "unknown image or PHP version exits 2" {
  run bin/build-chain.sh nope 8.5; [ "$status" -eq 2 ]
  run bin/build-chain.sh runtime 7.4; [ "$status" -eq 2 ]
}
@test "size within budget" { config_with '.size_budgets.runtime = 4'; run bin/size-check.sh runtime 8.5; [ "$status" -eq 0 ]; }
@test "size over budget" {
  config_with '.size_budgets.runtime = 3'
  run bin/size-check.sh runtime 8.5
  [ "$status" -eq 1 ]; [[ "$output" == *"over budget"* ]]
}
@test "a missing budget fails but still shows the size" {
  config_with '.size_budgets.runtime = null'
  run bin/size-check.sh runtime 8.5
  [ "$status" -eq 1 ]; [[ "$output" == *"4 MB compressed"*"is not set"* ]]
}
