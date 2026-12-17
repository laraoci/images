#!/usr/bin/env bash
# Loaded by every test file.
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
export PATH="$REPO/.tools/bin:$PATH"
cd "$REPO" || exit 1

# config_with <yq expression>: use a changed copy of the config in this test.
config_with() {
  yq "$1" "$REPO/config/images.yml" > "$BATS_TEST_TMPDIR/images.yml"
  export LARAOCI_CONFIG="$BATS_TEST_TMPDIR/images.yml"
}
