#!/usr/bin/env bash
# Print every tag of a repository, one per line. A repository that does not
# exist yet has no tags. Any other error fails, so that no dated tag is reused.
# Usage: registry-tags.sh <host>/<name>, for example ghcr.io/laraoci/runtime
# REGISTRY_USER and REGISTRY_PASSWORD, when set, are used to get a token.
set -euo pipefail
# shellcheck source=bin/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

[ $# -eq 1 ] && [[ $1 == */* ]] || fail "usage: registry-tags.sh <host>/<name>" 2
host=${1%%/*} name=${1#*/}
case $host in
  localhost:* | 127.0.0.1:*) scheme=http ;;
  *) scheme=https ;;
esac

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# get <url>: body in $tmp/body, headers in $tmp/headers, prints the status code.
get() {
  local auth=()
  [ -z "${token:-}" ] || auth=(-H "Authorization: Bearer $token")
  curl -sS --retry 3 "${auth[@]}" -D "$tmp/headers" -o "$tmp/body" -w '%{http_code}' "$1"
}

# A 401 names where to get a token: Bearer realm="...",service="...",scope="..."
get_token() {
  local challenge realm service scope creds=()
  challenge=$(grep -i '^www-authenticate:' "$tmp/headers" | tr -d '\r') || fail "$1: 401 without a challenge"
  realm=$(sed -n 's/.*realm="\([^"]*\)".*/\1/p' <<<"$challenge")
  service=$(sed -n 's/.*service="\([^"]*\)".*/\1/p' <<<"$challenge")
  scope=$(sed -n 's/.*scope="\([^"]*\)".*/\1/p' <<<"$challenge")
  [ -n "$realm" ] || fail "$1: cannot read the token realm"
  [ -z "${REGISTRY_USER:-}" ] || creds=(-u "$REGISTRY_USER:$REGISTRY_PASSWORD")
  token=$(curl -fsS --retry 3 "${creds[@]}" -G "$realm" \
    --data-urlencode "service=$service" --data-urlencode "scope=$scope" | jq -r '.token // .access_token') \
    || fail "$1: no token from $realm"
}

url="$scheme://$host/v2/$name/tags/list?n=1000"
while [ -n "$url" ]; do
  code=$(get "$url")
  if [ "$code" = 401 ] && [ -z "${token:-}" ]; then
    get_token "$1"
    code=$(get "$url")
  fi
  case $code in
    200) jq -r '.tags // [] | .[]' "$tmp/body" ;;
    404) jq -e '.errors[]? | select(.code == "NAME_UNKNOWN")' "$tmp/body" >/dev/null \
           || fail "$1: HTTP 404 that is not NAME_UNKNOWN"
         exit 0 ;;
    *) fail "$1: HTTP $code from $url" ;;
  esac
  # The next page, if any: Link: </v2/<name>/tags/list?n=1000&last=x>; rel="next"
  next=$(sed -n 's/^[Ll]ink: *<\([^>]*\)>.*rel="next".*/\1/p' "$tmp/headers" | tr -d '\r')
  url=${next:+$scheme://$host$next}
done
