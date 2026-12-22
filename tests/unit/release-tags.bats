#!/usr/bin/env bats
load helper

@test "a new day has no suffix" {
  run bin/release-date.sh 20261222 <<<$'latest\n8.5\n8.5-trixie-20261221'
  [ "$output" = 20261222 ]
}

@test "a second release on the same day gets -2" {
  run bin/release-date.sh 20261222 <<<'8.5-trixie-20261222'
  [ "$output" = 20261222-2 ]
}

@test "the highest suffix of the day counts" {
  run bin/release-date.sh 20261222 <<<$'8.5-trixie-20261222\n8.4.28-trixie-20261222-3\n8.3-trixie-20261221-7'
  [ "$output" = 20261222-4 ]
}

@test "signature and other tags are ignored" {
  run bin/release-date.sh 20261222 <<<$'sha256-0123abcd\n8.5-trixie-20261222x\nv8.5-trixie-20261222'
  [ "$output" = 20261222 ]
}

@test "the date must be YYYYMMDD" {
  run bin/release-date.sh 2026-12-22 </dev/null
  [ "$status" -eq 2 ]
}

@test "dated tags" {
  run bin/release-tags.sh dated 8.5 20261222-2
  [ "$output" = $'8.5-trixie-20261222-2\n8.5.13-trixie-20261222-2' ]
}

@test "rolling tags, latest only on the default version" {
  run bin/release-tags.sh rolling 8.5; [ "$output" = $'8.5\n8.5-trixie\nlatest' ]
  run bin/release-tags.sh rolling 8.4; [ "$output" = $'8.4\n8.4-trixie' ]
}

@test "tags follow a Debian override" {
  config_with '.php["8.4"].debian = "forky"'
  run bin/release-tags.sh rolling 8.4; [ "$output" = $'8.4\n8.4-forky' ]
}

@test "an unknown PHP version exits 2" {
  run bin/release-tags.sh rolling 9.9
  [ "$status" -eq 2 ]; [ "$output" = "unknown PHP version: 9.9" ]
}
