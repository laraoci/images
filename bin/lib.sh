#!/usr/bin/env bash
# Shared functions. Source this file, do not run it.

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
config=${LARAOCI_CONFIG:-$root/config/images.yml}
# Tests put their stubs in front with LARAOCI_STUBS.
export PATH="${LARAOCI_STUBS:+$LARAOCI_STUBS:}$root/.tools/bin:$PATH"

# fail <message> [exit code]
fail() {
  echo "$1" >&2
  exit "${2:-1}"
}

# The whole config as one line of JSON.
config_json() { yq -o=json -I=0 '.' "$config"; }

# Image names, one per line, each parent followed by its children.
# An image with an unknown parent, or in a loop, is never reached from the top.
ordered_images() {
  config_json | jq -r '
    .images as $images
    | def below($parent):
        $images | to_entries[] | select(.value.parent == $parent)
        | .key | ., below(.);
      [below(null)]
    | if length == ($images | length) then .[] else halt_error(1) end
  ' 2>/dev/null
}

# One image and everything built on top of it, one per line.
with_descendants() {
  config_json | jq -r --arg name "$1" '
    .images as $images
    | def below($parent):
        $images | to_entries[] | select(.value.parent == $parent)
        | .key | ., below(.);
      $name, below($name)
  '
}

# local_tag <image> <php version>: the name of an image built on this machine.
# localhost/ makes sure Docker never looks for it in a registry.
local_tag() { echo "localhost/laraoci/$1:$2"; }

# base_args <php version>: the build arguments of an image without a parent,
# one per line.
base_args() {
  local base name version
  base=$(config_json | jq -r --arg php "$1" '.php[$php].base // empty')
  [ -n "$base" ] || fail "no base image for PHP $1" 2
  name=${base%@*} version=${base#php:}
  printf '%s\n' \
    --build-arg "BASE_NAME=$name" \
    --build-arg "BASE_DIGEST=${base#*@}" \
    --build-arg "PHP_VERSION=${version%%-*}" \
    --build-arg "EXTENSIONS=$(config_json | jq -r '.extensions.core | join(" ")')"
}

# signer_identity <git ref>: the certificate identity that cosign verify expects
# for images published from that ref, as a regular expression.
signer_identity() {
  local workflow='^https://github\.com/laraoci/images/\.github/workflows/release\.yml@'
  case $1 in
    refs/tags/v*) echo "${workflow}refs/tags/v[0-9]+\.[0-9]+\.[0-9]+\$" ;;
    refs/heads/*) echo "${workflow}${1//./\\.}\$" ;;
    *) fail "no signer identity for ref: $1" 2 ;;
  esac
}
