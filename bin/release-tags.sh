#!/usr/bin/env bash
# Print the tags of one PHP version, one per line (docs/spec.md §7).
# dated: never move. rolling: move to each new release.
# Usage: release-tags.sh dated <php version> <date part>
#        release-tags.sh rolling <php version>
set -euo pipefail
# shellcheck source=bin/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

kind=${1:-} php=${2:-}
case $kind in
  dated) [ $# -eq 3 ] || fail "usage: release-tags.sh dated <php version> <date part>" 2 ;;
  rolling) [ $# -eq 2 ] || fail "usage: release-tags.sh rolling <php version>" 2 ;;
  *) fail "usage: release-tags.sh dated|rolling <php version> [date part]" 2 ;;
esac

entry=$(config_json | jq -c --arg php "$php" '.defaults.debian as $d | .php[$php] // empty | .debian //= $d')
[ -n "$entry" ] || fail "unknown PHP version: $php" 2
debian=$(jq -r .debian <<<"$entry")

if [ "$kind" = dated ]; then
  base=$(jq -r .base <<<"$entry")
  patch=${base#php:}
  patch=${patch%%-*}
  echo "$php-$debian-$3"
  echo "$patch-$debian-$3"
else
  echo "$php"
  echo "$php-$debian"
  [ "$(jq -r '.default == true' <<<"$entry")" = false ] || echo latest
fi
