#!/usr/bin/env bash
# Loaded by every structure test. bin/structure-test.sh sets NAME, IMAGE and PHP_VERSION.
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

# extend <extension>: build an image the way the README tells users to. jq
# stands for a package the user installed first, which must survive.
extend() {
  installer=$(grep -oE 'mlocati/php-extension-installer:[^,]+' images/runtime/Dockerfile)
  docker build --tag "$IMAGE-$1" - <<DOCKERFILE
FROM $IMAGE
USER root
RUN apt-get update && apt-get install -y --no-install-recommends jq
RUN --mount=type=bind,from=$installer,source=/usr/bin/install-php-extensions,target=/usr/local/bin/install-php-extensions \
    laraoci-add-extension $1
USER laravel
DOCKERFILE
}

# absent <image>: fail if a build tool or Ghostscript is in it.
absent() {
  run docker run --rm "$1" sh -c '
    for tool in gcc g++ cc cpp c++ as ld make autoconf re2c pkg-config gs \
      composer git node npm install-php-extensions magick convert ps; do
      command -v "$tool"
    done
    dpkg-query -W -f "\${Package}\n" | grep -E -- "-dev$|^(gcc|g\+\+|cpp|binutils|ghostscript|libgs)[0-9-]*(common)?$" | grep -vx gcc-14-base
    ls -d /usr/share/ghostscript 2>/dev/null
    true'
  [ "$status" -eq 0 ]
  [ -z "$output" ] || { echo "found: $output"; return 1; }
}
