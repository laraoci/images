#!/usr/bin/env bash
# Compare the compressed size of a local image with its budget.
# Usage: size-check.sh <image> <php version>
set -euo pipefail
# shellcheck source=bin/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

[ $# -eq 2 ] || fail "usage: size-check.sh <image> <php version>" 2
budget=$(config_json | jq -r --arg image "$1" '.size_budgets[$image]')
bytes=$(docker save "$(local_tag "$1" "$2")" | gzip | wc -c)
mb=$(((bytes + 999999) / 1000000))

echo "$1:$2 is $mb MB compressed, budget $budget MB"
[ "$budget" != null ] || fail "size_budgets.$1 is not set"
[ "$mb" -le "$budget" ] || fail "$1:$2 is over budget"
