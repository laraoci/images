#!/usr/bin/env bash
# Build an image, and first its parents, into the local Docker daemon.
# Usage: build-chain.sh <image> <php version>
set -euo pipefail
# shellcheck source=bin/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

[ $# -eq 2 ] || fail "usage: build-chain.sh <image> <php version>" 2
image=$1 php=$2
grep -qxF -- "$image" <<<"$(ordered_images)" || fail "unknown image: $image" 2

parent=$(config_json | jq -r --arg image "$image" '.images[$image].parent // empty')
if [ -n "$parent" ]; then
  "${BASH_SOURCE[0]}" "$parent" "$php"
  args=(--build-arg "PARENT=$(local_tag "$parent" "$php")")
else
  base=$(config_json | jq -r --arg php "$php" '.php[$php].base // empty')
  [ -n "$base" ] || fail "no base image for PHP $php" 2
  name=${base%@*} version=${base#php:}
  args=(
    --build-arg "BASE_NAME=$name"
    --build-arg "BASE_DIGEST=${base#*@}"
    --build-arg "PHP_VERSION=${version%%-*}"
    --build-arg "EXTENSIONS=$(config_json | jq -r '.extensions.core | join(" ")')"
  )
fi

docker build "${args[@]}" --file "$root/images/$image/Dockerfile" \
  --tag "$(local_tag "$image" "$php")" "$root"
