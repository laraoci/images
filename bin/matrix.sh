#!/usr/bin/env bash
# Print the build matrix as one line of JSON for GitHub Actions.
# depth is the number of parents: images of the same depth build in one wave.
# Usage: matrix.sh [--images a,b] [--platforms a,b] [--include-deprecated] [--built]
set -euo pipefail
# shellcheck source=bin/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

order=$(ordered_images) || fail "invalid image parents, run bin/validate-config.sh"
images=$(paste -sd, <<<"$order")
platforms=$(config_json | jq -r '.defaults.platforms | join(",")')
all_platforms=$platforms
deprecated=false
built=false

while [ $# -gt 0 ]; do
  case $1 in
    --images)    [ $# -ge 2 ] || fail "--images needs a value" 2;    images=$2;    shift 2 ;;
    --platforms) [ $# -ge 2 ] || fail "--platforms needs a value" 2; platforms=$2; shift 2 ;;
    --include-deprecated) deprecated=true; shift ;;
    --built) built=true; shift ;;
    *) fail "unknown option: $1" 2 ;;
  esac
done

# check_known <what> <given, comma-separated> <allowed, one per line>
check_known() {
  local item
  for item in ${2//,/ }; do
    grep -qxF -- "$item" <<<"$3" || fail "unknown $1: $item" 2
  done
}
check_known image "$images" "$order"
check_known platform "$platforms" "${all_platforms//,/$'\n'}"

# --built leaves out images that are planned but have no Dockerfile yet.
if $built; then
  images=$(for i in ${images//,/ }; do [ ! -f "$root/images/$i/Dockerfile" ] || echo "$i"; done | paste -sd,)
fi

config_json | jq -c \
  --arg order "$order" --arg images "$images" \
  --arg platforms "$platforms" --argjson deprecated "$deprecated" '
  def depth($image): .images[$image].parent as $p | if $p then 1 + depth($p) else 0 end;
  . as $c
  | ($images | split(",")) as $wanted
  | { "linux/amd64": "ubuntu-24.04", "linux/arm64": "ubuntu-24.04-arm" } as $runners
  | { include: [
      ($order | split("\n"))[] as $image
      | select(any($wanted[]; . == $image))
      | $c.php | to_entries[] as { key: $php, value: $v }
      | select($v.status == "supported" or $deprecated)
      | ($platforms | split(","))[] as $platform
      | {
          image: $image,
          parent: $c.images[$image].parent,
          depth: ($c | depth($image)),
          php: $php,
          default: ($v.default == true),
          debian: ($v.debian // $c.defaults.debian),
          platform: $platform,
          runner: $runners[$platform]
        }
    ] }'
