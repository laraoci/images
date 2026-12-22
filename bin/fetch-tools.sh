#!/usr/bin/env bash
# Download the tools pinned in tools.env into .tools/bin and verify each one.
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
dir=${LARAOCI_TOOLS_DIR:-$root/.tools}
# shellcheck source=tools.env
source "${LARAOCI_TOOLS_ENV:-$root/tools.env}"

mkdir -p "$dir/bin"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# fetch <name> <url> <sha256>: returns 1 when the tool is already installed.
# On success the verified download is in $tmp/<name>.
fetch() {
  local name=$1 url=$2 sha=$3
  if [ -x "$dir/bin/$name" ] && [ "$(cat "$dir/$name.sha256" 2>/dev/null)" = "$sha" ]; then
    return 1
  fi
  rm -f "$dir/bin/$name" "$dir/$name.sha256"
  echo "fetching $name" >&2
  curl -fsSL --retry 3 -o "$tmp/$name" "$url"
  if ! echo "$sha  $tmp/$name" | sha256sum --check --status; then
    echo "$name: checksum mismatch" >&2
    exit 1
  fi
}

# The marker is written last, so an interrupted install is never trusted.
installed() { echo "$2" > "$dir/$1.sha256"; }

if fetch yq "$YQ_URL" "$YQ_SHA256"; then
  install -m 0755 "$tmp/yq" "$dir/bin/yq"
  installed yq "$YQ_SHA256"
fi

if fetch bats "$BATS_URL" "$BATS_SHA256"; then
  rm -rf "$dir/bats" && mkdir "$dir/bats"
  tar -xzf "$tmp/bats" -C "$dir/bats" --strip-components=1
  ln -sfn ../bats/bin/bats "$dir/bin/bats"
  installed bats "$BATS_SHA256"
fi

if fetch shellcheck "$SHELLCHECK_URL" "$SHELLCHECK_SHA256"; then
  mkdir "$tmp/sc"
  tar -xJf "$tmp/shellcheck" -C "$tmp/sc" --strip-components=1
  install -m 0755 "$tmp/sc/shellcheck" "$dir/bin/shellcheck"
  installed shellcheck "$SHELLCHECK_SHA256"
fi

if fetch actionlint "$ACTIONLINT_URL" "$ACTIONLINT_SHA256"; then
  tar -xzf "$tmp/actionlint" -C "$dir/bin" actionlint
  installed actionlint "$ACTIONLINT_SHA256"
fi

if fetch trivy "$TRIVY_URL" "$TRIVY_SHA256"; then
  tar -xzf "$tmp/trivy" -C "$dir/bin" trivy
  installed trivy "$TRIVY_SHA256"
fi

if fetch cosign "$COSIGN_URL" "$COSIGN_SHA256"; then
  install -m 0755 "$tmp/cosign" "$dir/bin/cosign"
  installed cosign "$COSIGN_SHA256"
fi
