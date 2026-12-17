#!/usr/bin/env bats
load helper

@test "every action is pinned by commit SHA" {
  run grep -rnE '^\s*-?\s*uses:' .github/workflows
  [ "$status" -eq 0 ]
  ! grep -vE '@[0-9a-f]{40} # v' <<<"$output"
}
@test "workflow token is read-only" {
  [ "$(yq '.permissions | to_entries | map(.key + "=" + .value) | join(",")' .github/workflows/pr.yml)" = "contents=read" ]
}
@test "the workflow never repeats a PHP version" { ! grep -nE '8\.[0-9]' .github/workflows/pr.yml; }
@test "ready waits for every other job" {
  [ "$(yq '.jobs.ready.needs | sort | join(",")' .github/workflows/pr.yml)" = "$(yq '.jobs | keys | filter(. != "ready") | sort | join(",")' .github/workflows/pr.yml)" ]
}
