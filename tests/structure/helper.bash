#!/usr/bin/env bash
# Loaded by every structure test. bin/structure-test.sh sets IMAGE and PHP_VERSION.
bats_require_minimum_version 1.5.0
load ../unit/helper

# One container for the whole file. inside() runs a command in it as the app user.
setup_file() {
  CONTAINER=$(docker run -d "$IMAGE" sleep infinity)
  export CONTAINER
}
teardown_file() { docker rm -f "$CONTAINER" >/dev/null; }
inside() { docker exec -i "$CONTAINER" "$@"; }

# settings [docker run options]: every PHP setting as FPM sees it. The php
# binary is no use here, because it always sets max_execution_time to 0.
settings() { docker run --rm "$@" "$IMAGE" php-fpm -i; }

# has <setting> <value>: look in $output.
# shellcheck disable=SC2154 # bats sets output
has() {
  grep -qxF -- "$1 => $2 => $2" <<<"$output" || {
    echo "expected $1 = $2, got: $(grep -F -- "$1 =>" <<<"$output")"
    return 1
  }
}
