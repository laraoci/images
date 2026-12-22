#!/usr/bin/env bash
# Read changed paths on stdin, print the images to rebuild, comma-separated.
# The first matching rule wins. A path no rule knows rebuilds everything:
# an extra build is cheap, a missed one is not.
set -euo pipefail
# shellcheck source=bin/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

order=$(ordered_images) || fail "invalid image parents, run bin/validate-config.sh"
affected=

while IFS= read -r path || [ -n "$path" ]; do
  case $path in
    '') ;;
    *.md | docs/* | docs-site/* | tests/unit/* | LICENSE | .editorconfig | .gitignore) ;;
    # Only the release workflow uses these. The rehearsal tests them.
    .github/workflows/release.yml | .github/workflows/build-wave.yml | .trivyignore.yaml) ;;
    bin/release-*.sh | bin/registry-tags.sh | bin/pull-release.sh | bin/scan-gate.sh | bin/publish.sh) ;;
    config/php/zz-laraoci.conf) affected+=$'\n'fpm ;;
    images/*/*)
      name=${path#images/}
      name=${name%%/*}
      if grep -qxF -- "$name" <<<"$order"; then
        affected+=$'\n'$(with_descendants "$name")
      else
        affected=$order
        break
      fi
      ;;
    *)
      affected=$order
      break
      ;;
  esac
done

# Keep build order and drop duplicates.
while IFS= read -r image; do
  if grep -qxF -- "$image" <<<"$affected"; then echo "$image"; fi
done <<<"$order" | paste -sd,
