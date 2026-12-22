#!/usr/bin/env bash
# Build one image for one platform, push it by digest without a tag, and print
# the digest. The current buildx builder must use the docker-container driver,
# which can push the SBOM and provenance with the image.
# Usage: release-build.sh <image> <php version> <platform> <registry> <date part> [<parent digest>]
set -euo pipefail
# shellcheck source=bin/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

[ $# -ge 5 ] && [ $# -le 6 ] \
  || fail "usage: release-build.sh <image> <php version> <platform> <registry> <date part> [<parent digest>]" 2
image=$1 php=$2 platform=$3 registry=$4 day=$5 parent_digest=${6:-}
grep -qxF -- "$image" <<<"$(ordered_images)" || fail "unknown image: $image" 2

parent=$(config_json | jq -r --arg image "$image" '.images[$image].parent // empty')
if [ -n "$parent" ]; then
  [ -n "$parent_digest" ] || fail "$image needs the digest of $parent" 2
  args=(
    --build-arg "PARENT=$registry/$parent@$parent_digest"
    --label "org.opencontainers.image.base.name=$registry/$parent"
    --label "org.opencontainers.image.base.digest=$parent_digest"
  )
else
  [ -z "$parent_digest" ] || fail "$image has no parent" 2
  out=$(base_args "$php")
  mapfile -t args <<<"$out"
fi

# The patch-dated tag, such as 8.5.13-trixie-20261222, is the version label.
version=$("$root/bin/release-tags.sh" dated "$php" "$day" | tail -n 1)

output="type=image,name=$registry/$image,push-by-digest=true,name-canonical=true,push=true"
case $registry in localhost:* | 127.0.0.1:*) output+=",registry.insecure=true" ;; esac

meta=$(mktemp)
trap 'rm -f "$meta"' EXIT

docker buildx build "${args[@]}" \
  --platform "$platform" \
  --provenance=mode=max --sbom=true \
  --label "org.opencontainers.image.version=$version" \
  --label "org.opencontainers.image.created=$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  --label "org.opencontainers.image.revision=$(git -C "$root" rev-parse HEAD)" \
  --output "$output" \
  --metadata-file "$meta" \
  --file "$root/images/$image/Dockerfile" "$root" >&2

digest=$(jq -r '."containerimage.digest" // empty' "$meta")
[[ $digest == sha256:* ]] || fail "no digest from the build of $image $php $platform"
echo "$digest"
