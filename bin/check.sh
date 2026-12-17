#!/usr/bin/env bash
# Run every check. CI runs exactly this.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

bin/fetch-tools.sh
export PATH="$PWD/.tools/bin:$PATH"

mapfile -t scripts < <(git ls-files --cached --others --exclude-standard '*.sh' '*.bash')
shellcheck -x "${scripts[@]}"
actionlint
bin/validate-config.sh
bats tests/unit
