#!/usr/bin/env bats
load helper
ALL=runtime,cli,queue,scheduler,fpm,builder
affects() { # <expected> <path>...
  local want=$1; shift
  run bin/affected.sh < <(printf '%s\n' "$@")
  [ "$status" -eq 0 ]; [ "$output" = "$want" ]
}

@test "runtime rebuilds everything" { affects "$ALL" images/runtime/Dockerfile; }
@test "cli rebuilds its children" { affects cli,queue,scheduler images/cli/Dockerfile; }
@test "a leaf rebuilds itself" { affects queue images/queue/Dockerfile; }
@test "the pool file" { affects fpm config/php/zz-laraoci.conf; }
@test "shared config" { affects "$ALL" config/php/90-laraoci.ini; }
@test "docs rebuild nothing" { affects "" docs/spec.md README.md images/cli/README.md; }
@test "release-only files rebuild nothing" {
  affects "" .github/workflows/release.yml .github/workflows/build-wave.yml .trivyignore.yaml \
    bin/release-build.sh bin/release-date.sh bin/release-tags.sh bin/registry-tags.sh \
    bin/pull-release.sh bin/scan-gate.sh bin/publish.sh
}
@test "the shared library rebuilds everything" { affects "$ALL" bin/lib.sh; }
@test "several paths are merged in build order" { affects queue,fpm images/fpm/Dockerfile images/queue/Dockerfile; }
@test "an unknown path rebuilds everything" { affects "$ALL" config/new-thing/file; }
@test "a removed image folder rebuilds everything" { affects "$ALL" images/gone/Dockerfile; }
@test "a path with spaces" { affects queue "images/queue/a file"; }
@test "no input" { run bin/affected.sh </dev/null; [ "$status" -eq 0 ]; [ -z "$output" ]; }
@test "the output feeds matrix.sh" {
  run bin/matrix.sh --images "$(echo docs/x.md | bin/affected.sh)"
  [ "$output" = '{"include":[]}' ]
}
