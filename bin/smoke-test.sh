#!/usr/bin/env bash
# Build the example app on local images and test it.
# Usage: smoke-test.sh <php version>. Needs cli, fpm, builder, queue and scheduler,
# see build-chain.sh.
set -euo pipefail
# shellcheck source=bin/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

[ $# -eq 1 ] || fail "usage: smoke-test.sh <php version>" 2
PHP_VERSION=$1 bats "$root/tests/smoke"
