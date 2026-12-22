#!/usr/bin/env bash
# Pull images pushed by release-build.sh for this machine's architecture and
# tag them as local images, so the structure and smoke tests run unchanged on
# exactly what will be published.
# Usage: pull-release.sh <registry> <php version> <digest folder> <image>...
# The folder holds one file per image, PHP version and architecture, such as
# fpm-8.5-arm64, with the digest inside.
set -euo pipefail
# shellcheck source=bin/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

[ $# -ge 4 ] || fail "usage: pull-release.sh <registry> <php version> <digest folder> <image>..." 2
registry=$1 php=$2 dir=$3
shift 3
case $(uname -m) in
  x86_64) arch=amd64 ;;
  aarch64) arch=arm64 ;;
  *) fail "unsupported architecture: $(uname -m)" ;;
esac

for image in "$@"; do
  file="$dir/$image-$php-$arch"
  [ -s "$file" ] || fail "no digest file: $file"
  ref="$registry/$image@$(cat "$file")"
  docker pull --quiet "$ref" >/dev/null
  docker tag "$ref" "$(local_tag "$image" "$php")"
  echo "$(local_tag "$image" "$php") is $ref"
done
