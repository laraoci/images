#!/usr/bin/env bash
# Tag, sign and verify a release whose legs have passed every gate.
# 1. Check that no dated tag of this release exists: dated tags never move.
# 2. For each image and PHP version: merge the platform digests under the dated
#    tags, sign the result and verify the signature.
# 3. Only when all of that worked: move the rolling tags to the same digests.
# Usage: publish.sh <registry> <date part> <digest folder>
# GITHUB_REF names the ref of the run, and with it the signer identity.
# Prints one Markdown table row per image and PHP version.
set -euo pipefail
# shellcheck source=bin/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

[ $# -eq 3 ] || fail "usage: publish.sh <registry> <date part> <digest folder>" 2
registry=$1 day=$2 dir=$3
identity=$(signer_identity "${GITHUB_REF:?GITHUB_REF is not set}")
issuer=https://token.actions.githubusercontent.com
mapfile -t images < <(ordered_images)
mapfile -t versions < <(config_json | jq -r '.php | to_entries[] | select(.value.status == "supported") | .key')
mapfile -t archs < <(config_json | jq -r '.defaults.platforms[] | sub("^linux/"; "")')
published=()

for image in "${images[@]}"; do
  existing=$("$root/bin/registry-tags.sh" "$registry/$image")
  for php in "${versions[@]}"; do
    while IFS= read -r tag; do
      ! grep -qxF -- "$tag" <<<"$existing" || fail "$registry/$image:$tag exists already"
    done < <("$root/bin/release-tags.sh" dated "$php" "$day")
    for arch in "${archs[@]}"; do
      [ -s "$dir/$image-$php-$arch" ] || fail "no digest file: $dir/$image-$php-$arch"
    done
  done
done

for image in "${images[@]}"; do
  for php in "${versions[@]}"; do
    sources=() tags=()
    for arch in "${archs[@]}"; do
      sources+=("$registry/$image@$(cat "$dir/$image-$php-$arch")")
    done
    mapfile -t dated < <("$root/bin/release-tags.sh" dated "$php" "$day")
    for tag in "${dated[@]}"; do tags+=(--tag "$registry/$image:$tag"); done

    docker buildx imagetools create "${tags[@]}" \
      --annotation "index:org.opencontainers.image.description=LaraOCI $image, PHP $php" \
      --annotation "index:org.opencontainers.image.source=https://github.com/laraoci/images" \
      --annotation "index:org.opencontainers.image.licenses=MIT" \
      "${sources[@]}" >&2
    digest=$(docker buildx imagetools inspect "$registry/$image:${dated[0]}" --format '{{json .Manifest}}' | jq -r .digest)
    [[ $digest == sha256:* ]] || fail "no digest for $registry/$image:${dated[0]}"

    cosign sign --yes "$registry/$image@$digest" >&2
    cosign verify --certificate-identity-regexp "$identity" --certificate-oidc-issuer "$issuer" \
      "$registry/$image@$digest" >/dev/null
    published+=("$image $php $digest")
  done
done

for entry in "${published[@]}"; do
  read -r image php digest <<<"$entry"
  tags=()
  while IFS= read -r tag; do tags+=(--tag "$registry/$image:$tag"); done \
    < <("$root/bin/release-tags.sh" rolling "$php")
  docker buildx imagetools create "${tags[@]}" "$registry/$image@$digest" >&2
  mapfile -t dated < <("$root/bin/release-tags.sh" dated "$php" "$day")
  echo "| \`$image\` | $php | \`${dated[*]}\` | \`$digest\` |"
done
