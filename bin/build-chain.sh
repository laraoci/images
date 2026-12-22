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
  out=$(base_args "$php")
  mapfile -t args <<<"$out"
fi

docker build "${args[@]}" --file "$root/images/$image/Dockerfile" \
  --tag "$(local_tag "$image" "$php")" "$root"
