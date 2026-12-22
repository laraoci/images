#!/usr/bin/env bats
load helper
q() { jq -r "$1" <<<"$output"; }

@test "the full matrix has 36 entries" { run bin/matrix.sh; [ "$(q '.include|length')" -eq 36 ]; }
@test "output is a single line" { run bin/matrix.sh; [ "$status" -eq 0 ]; [ "${#lines[@]}" -eq 1 ]; }
@test "parents come before children" {
  run bin/matrix.sh --platforms linux/amd64
  [ "$(q '[.include[].image]|index("runtime") < index("cli") and index("cli") < index("queue")')" = true ]
}
@test "a full entry" {
  run bin/matrix.sh --images queue --platforms linux/arm64
  [ "$(q '.include[]|select(.php=="8.5")|tojson')" = '{"image":"queue","parent":"cli","depth":2,"php":"8.5","default":true,"debian":"trixie","platform":"linux/arm64","runner":"ubuntu-24.04-arm"}' ]
}
@test "depth counts the parents" {
  run bin/matrix.sh --platforms linux/amd64
  [ "$(q '[.include[]|select(.php=="8.5")|"\(.image)=\(.depth)"]|join(",")')" = runtime=0,cli=1,queue=2,scheduler=2,fpm=1,builder=1 ]
}
@test "runtime has a null parent" { run bin/matrix.sh --images runtime; [ "$(q '.include[0].parent')" = null ]; }
@test "no images gives an empty matrix" { run bin/matrix.sh --images ""; [ "$output" = '{"include":[]}' ]; }
@test "deprecated versions are left out unless asked for" {
  config_with '.php["8.3"] = {"status": "deprecated", "deprecated_on": "2027-12-31"}'
  run bin/matrix.sh; [ "$(q '.include|length')" -eq 24 ]
  run bin/matrix.sh --include-deprecated; [ "$(q '.include|length')" -eq 36 ]
}
@test "a PHP version can override Debian" {
  config_with '.php["8.5"].debian = "forky"'
  run bin/matrix.sh
  [ "$(q '[.include[]|select(.php=="8.5").debian]|unique|join(",")')" = forky ]
}
@test "a new PHP version needs only the config" {
  config_with '.php["8.6"] = {"status": "supported"}'
  run bin/matrix.sh; [ "$(q '.include|length')" -eq 48 ]
}
@test "unknown image, platform or option exits 2" {
  run bin/matrix.sh --images nope; [ "$status" -eq 2 ]; [[ "$output" == *"unknown image: nope"* ]]
  run bin/matrix.sh --platforms linux/s390x; [ "$status" -eq 2 ]
  run bin/matrix.sh --wat; [ "$status" -eq 2 ]
}
@test "--built keeps only images that have a Dockerfile" {
  run bin/matrix.sh --built
  [ "$(q '[.include[].image]|unique[]')" = "$(for f in images/*/Dockerfile; do basename "$(dirname "$f")"; done | sort)" ]
}

