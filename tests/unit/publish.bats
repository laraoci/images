#!/usr/bin/env bats
load helper
setup() { use_stubs; }

@test "the tag identity accepts release tags only" {
  source bin/lib.sh
  re=$(signer_identity refs/tags/v0.1.0)
  workflow=https://github.com/laraoci/images/.github/workflows/release.yml
  grep -qE "$re" <<<"$workflow@refs/tags/v12.3.45"
  ! grep -qE "$re" <<<"$workflow@refs/tags/v0.1.0-rc.1"
  ! grep -qE "$re" <<<"$workflow@refs/heads/main"
  ! grep -qE "$re" <<<"https://github.com/someone/images/.github/workflows/release.yml@refs/tags/v0.1.0"
}

@test "a rehearsal identity names its branch" {
  source bin/lib.sh
  re=$(signer_identity refs/heads/m4.fix)
  workflow=https://github.com/laraoci/images/.github/workflows/release.yml
  grep -qE "$re" <<<"$workflow@refs/heads/m4.fix"
  ! grep -qE "$re" <<<"$workflow@refs/heads/m4xfix"
}

# publish.sh with a fake registry (curl), docker and cosign.
publish() {
  stub curl 'while [ $# -gt 0 ]; do case $1 in -o) body=$2 ;; -D) : > "$2" ;; esac; shift; done
echo "{\"tags\": [\"${EXISTING:-none}\"]}" > "$body"; printf 200'
  stub docker 'echo "docker $*" >> "$LOG"
[ "$2 $3" != "imagetools inspect" ] || echo "{\"digest\": \"sha256:index\"}"'
  stub cosign 'echo "cosign $*" >> "$LOG"
[ "$1" != verify ] || [ -z "${VERIFY_FAILS:-}" ]'
  mkdir -p "$BATS_TEST_TMPDIR/d"
  for image in runtime cli fpm builder queue scheduler; do
    for php in 8.3 8.4 8.5; do
      for a in amd64 arm64; do echo "sha256:$a" > "$BATS_TEST_TMPDIR/d/$image-$php-$a"; done
    done
  done
  GITHUB_REF=${REF:-refs/tags/v0.1.0} run bin/publish.sh ghcr.io/x 20261222 "$BATS_TEST_TMPDIR/d"
}
@test "publish signs and verifies everything before a rolling tag moves" {
  publish
  [ "$status" -eq 0 ]; [ "${#lines[@]}" -eq 18 ]
  [ "$(grep -c '^cosign sign --yes ghcr.io/x/[a-z]*@sha256:index$' "$LOG")" -eq 18 ]
  [ "$(grep -c '^cosign verify ' "$LOG")" -eq 18 ]
  last_verify=$(grep -n '^cosign verify' "$LOG" | tail -n 1 | cut -d: -f1)
  first_rolling=$(grep -n 'imagetools create --tag ghcr.io/x/runtime:8.3 ' "$LOG" | cut -d: -f1)
  [ "$last_verify" -lt "$first_rolling" ]
  grep -qF -- "--tag ghcr.io/x/fpm:8.5-trixie-20261222 --tag ghcr.io/x/fpm:8.5.13-trixie-20261222 " "$LOG"
  grep -qF "ghcr.io/x/fpm@sha256:amd64 ghcr.io/x/fpm@sha256:arm64" "$LOG"
  grep -qF "imagetools create --tag ghcr.io/x/fpm:8.5 --tag ghcr.io/x/fpm:8.5-trixie --tag ghcr.io/x/fpm:latest ghcr.io/x/fpm@sha256:index" "$LOG"
  grep -qF 'release\.yml@refs/tags/v[0-9]+\.[0-9]+\.[0-9]+$' "$LOG"
}

@test "an existing dated tag stops publish before anything is created" {
  EXISTING=8.5-trixie-20261222 publish
  [ "$status" -eq 1 ]; [ "$output" = "ghcr.io/x/runtime:8.5-trixie-20261222 exists already" ]
  ! grep -q 'imagetools create' "$LOG"
}

@test "a failed verification moves no rolling tag" {
  VERIFY_FAILS=1 publish
  [ "$status" -eq 1 ]
  ! grep -q 'imagetools create --tag ghcr.io/x/runtime:8.3 ' "$LOG"
}

@test "a rehearsal verifies with its branch identity" {
  REF=refs/heads/main publish
  [ "$status" -eq 0 ]
  grep -qF 'release\.yml@refs/heads/main$' "$LOG"
}

@test "a missing digest stops publish before anything is created" {
  publish
  rm "$BATS_TEST_TMPDIR/d/scheduler-8.5-arm64"; : > "$LOG"
  GITHUB_REF=refs/tags/v0.1.0 run bin/publish.sh ghcr.io/x 20261222 "$BATS_TEST_TMPDIR/d"
  [ "$status" -eq 1 ]; [[ "$output" == "no digest file: "*"/scheduler-8.5-arm64" ]]
  ! grep -q 'imagetools create' "$LOG"
}

@test "the README's cosign command expects the release identity" {
  source bin/lib.sh
  re=$(sed -n "s/.*--certificate-identity-regexp '\([^']*\)'.*/\1/p" README.md)
  [ "$re" = "$(signer_identity refs/tags/v0.1.0)" ]
}
