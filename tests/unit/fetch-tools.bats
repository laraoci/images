#!/usr/bin/env bats
load helper

@test "installs all four tools" {
  for t in yq bats shellcheck actionlint; do [ -x ".tools/bin/$t" ]; done
  yq --version | grep -qF 4.55.1
}

@test "a wrong checksum fails, names the tool and leaves no binary" {
  sed 's/^YQ_SHA256=.*/YQ_SHA256=0000/' tools.env > "$BATS_TEST_TMPDIR/tools.env"
  LARAOCI_TOOLS_ENV="$BATS_TEST_TMPDIR/tools.env" \
  LARAOCI_TOOLS_DIR="$BATS_TEST_TMPDIR/t" run bin/fetch-tools.sh
  [ "$status" -eq 1 ]
  [[ "$output" == *"yq: checksum mismatch"* ]]
  [ ! -e "$BATS_TEST_TMPDIR/t/bin/yq" ]
}

@test "a second run downloads nothing" {
  PATH="$BATS_TEST_TMPDIR/stub:$PATH"; mkdir "$BATS_TEST_TMPDIR/stub"
  printf '#!/bin/sh\necho CURL CALLED >&2; exit 9\n' > "$BATS_TEST_TMPDIR/stub/curl"
  chmod +x "$BATS_TEST_TMPDIR/stub/curl"
  run bin/fetch-tools.sh
  [ "$status" -eq 0 ]
}
