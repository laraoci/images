#!/usr/bin/env bats
load helper
setup() { use_stubs; }
arch() { case $(uname -m) in x86_64) echo amd64 ;; aarch64) echo arm64 ;; esac; }

@test "a leg pushes by digest with SBOM, provenance and labels" {
  stub docker 'echo "docker $*" >> "$LOG"
while [ $# -gt 0 ]; do [ "$1" != --metadata-file ] || echo "{\"containerimage.digest\": \"sha256:abc\"}" > "$2"; shift; done'
  run bin/release-build.sh runtime 8.5 linux/arm64 ghcr.io/x 20261222
  [ "$status" -eq 0 ]; [ "$output" = sha256:abc ]
  for want in "--platform linux/arm64" --provenance=mode=max --sbom=true \
    "type=image,name=ghcr.io/x/runtime,push-by-digest=true,name-canonical=true,push=true" \
    "BASE_NAME=php:8.5.13-fpm-trixie" "org.opencontainers.image.version=8.5.13-trixie-20261222"; do
    grep -qF -- "$want" "$LOG"
  done
}

@test "a child builds from its parent's digest and names it" {
  stub docker 'echo "docker $*" >> "$LOG"
while [ $# -gt 0 ]; do [ "$1" != --metadata-file ] || echo "{\"containerimage.digest\": \"sha256:abc\"}" > "$2"; shift; done'
  run bin/release-build.sh queue 8.4 linux/amd64 ghcr.io/x 20261222 sha256:p
  [ "$status" -eq 0 ]
  grep -qF "PARENT=ghcr.io/x/cli@sha256:p" "$LOG"
  grep -qF "org.opencontainers.image.base.name=ghcr.io/x/cli" "$LOG"
  grep -qF "org.opencontainers.image.base.digest=sha256:p" "$LOG"
}

@test "parent digests are checked" {
  run bin/release-build.sh cli 8.5 linux/amd64 ghcr.io/x 20261222
  [ "$status" -eq 2 ]; [ "$output" = "cli needs the digest of runtime" ]
  run bin/release-build.sh runtime 8.5 linux/amd64 ghcr.io/x 20261222 sha256:p
  [ "$status" -eq 2 ]; [ "$output" = "runtime has no parent" ]
}

@test "pull-release tags this machine's digest as the local image" {
  stub docker 'echo "docker $*" >> "$LOG"'
  mkdir "$BATS_TEST_TMPDIR/d"
  echo sha256:d > "$BATS_TEST_TMPDIR/d/fpm-8.5-$(arch)"
  run bin/pull-release.sh ghcr.io/x 8.5 "$BATS_TEST_TMPDIR/d" fpm
  [ "$status" -eq 0 ]
  [ "$(cat "$LOG")" = $'docker pull --quiet ghcr.io/x/fpm@sha256:d\ndocker tag ghcr.io/x/fpm@sha256:d localhost/laraoci/fpm:8.5' ]
  run bin/pull-release.sh ghcr.io/x 8.5 "$BATS_TEST_TMPDIR/d" cli
  [ "$status" -eq 1 ]; [[ "$output" == "no digest file: "*"/cli-8.5-$(arch)" ]]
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
