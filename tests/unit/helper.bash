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

# use_stubs: commands made with stub come before the real ones, also in the
# scripts under test (lib.sh reads LARAOCI_STUBS). Stubs log to $LOG.
use_stubs() {
  mkdir -p "$BATS_TEST_TMPDIR/stubs"
  export LARAOCI_STUBS="$BATS_TEST_TMPDIR/stubs" LOG="$BATS_TEST_TMPDIR/log"
  touch "$LOG"
}

# stub <name> <bash code>: a fake command.
stub() {
  printf '#!/usr/bin/env bash\n%s\n' "$2" > "$LARAOCI_STUBS/$1"
  chmod +x "$LARAOCI_STUBS/$1"
}
