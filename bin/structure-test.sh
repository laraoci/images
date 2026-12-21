#!/usr/bin/env bash
# Test a local image: the shared tests, then its own if it has any.
# Usage: structure-test.sh <image> <php version>
set -euo pipefail
# shellcheck source=bin/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

[ $# -eq 2 ] || fail "usage: structure-test.sh <image> <php version>" 2
NAME=$1
IMAGE=$(local_tag "$1" "$2")
PHP_VERSION=$2
export NAME IMAGE PHP_VERSION

tests=("$root/tests/structure/common.bats")
[ ! -f "$root/tests/structure/$1.bats" ] || tests+=("$root/tests/structure/$1.bats")
bats "${tests[@]}"
