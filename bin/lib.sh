#!/usr/bin/env bash
# Shared functions. Source this file, do not run it.

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
config=${LARAOCI_CONFIG:-$root/config/images.yml}
export PATH="$root/.tools/bin:$PATH"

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
