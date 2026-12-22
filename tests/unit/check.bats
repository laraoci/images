#!/usr/bin/env bats
load helper

@test "every action is pinned by commit SHA" {
  run grep -rnE '^\s*-?\s*uses:' .github/workflows
  [ "$status" -eq 0 ]
  ! grep -vE '@[0-9a-f]{40} # v|uses: \./\.github/workflows/' <<<"$output"
}
@test "the release token is read-only unless a job asks" {
  [ "$(yq '.permissions | to_entries | map(.key + "=" + .value) | join(",")' .github/workflows/release.yml)" = "contents=read" ]
}
@test "only the publish job can sign" {
  [ "$(yq '[.jobs | to_entries[] | select(.value.permissions["id-token"] == "write") | .key] | join(",")' .github/workflows/release.yml)" = publish ]
  ! grep -q id-token .github/workflows/build-wave.yml
}
@test "the release workflows never repeat a PHP version" {
  run grep -nE '8\.[0-9]' .github/workflows/release.yml .github/workflows/build-wave.yml
  ! grep -vE '@[0-9a-f]{40} # v[0-9.]+$|^$' <<<"$output"
}
@test "workflow token is read-only" {
  [ "$(yq '.permissions | to_entries | map(.key + "=" + .value) | join(",")' .github/workflows/pr.yml)" = "contents=read" ]
}
@test "the workflow never repeats a PHP version" { ! grep -nE '8\.[0-9]' .github/workflows/pr.yml; }
@test "ready waits for every other job" {
  [ "$(yq '.jobs.ready.needs | sort | join(",")' .github/workflows/pr.yml)" = "$(yq '.jobs | keys | filter(. != "ready") | sort | join(",")' .github/workflows/pr.yml)" ]
}
@test "the build wave uses every input it is given" {
  for input in $(yq '.on.workflow_call.inputs | keys | .[]' .github/workflows/build-wave.yml); do
    grep -qF "inputs.$input " .github/workflows/build-wave.yml || grep -qF "inputs.$input)" .github/workflows/build-wave.yml
  done
}
