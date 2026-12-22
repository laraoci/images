#!/usr/bin/env bash
# Print the date part of this release's dated tags: the date, or the date with
# a suffix when that date is already taken. Reads the existing tags on stdin.
# Usage: registry-tags.sh <repository> | release-date.sh <YYYYMMDD>
set -euo pipefail
# shellcheck source=bin/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

[ $# -eq 1 ] || fail "usage: release-date.sh <YYYYMMDD>" 2
[[ $1 =~ ^[0-9]{8}$ ]] || fail "not a date: $1" 2
day=$1

# Dated tags look like 8.5-trixie-20261222 or 8.5.13-trixie-20261222-2.
# The first release of a day has no suffix and counts as 1.
last=0
while IFS= read -r tag; do
  if [[ $tag =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?-[a-z]+-$day(-([0-9]+))?$ ]]; then
    n=${BASH_REMATCH[3]:-1}
    [ "$n" -le "$last" ] || last=$n
  fi
done

if [ "$last" -eq 0 ]; then echo "$day"; else echo "$day-$((last + 1))"; fi
