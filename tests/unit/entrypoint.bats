#!/usr/bin/env bats
load helper

setup() {
  # Stands in for upstream's script: prints each argument on its own line.
  mkdir "$BATS_TEST_TMPDIR/stub"
  printf '#!/bin/sh\nprintf "%%s\\n" "$@"\n' > "$BATS_TEST_TMPDIR/stub/docker-php-entrypoint"
  chmod +x "$BATS_TEST_TMPDIR/stub/docker-php-entrypoint"
  PATH="$BATS_TEST_TMPDIR/stub:$PATH"
}

@test "passes the command on unchanged" {
  run bin/entrypoint.sh php -r 'echo "a b";'
  [ "$status" -eq 0 ]
  [ "$output" = $'php\n-r\necho "a b";' ]
}
@test "a flag goes to php by default" { run bin/entrypoint.sh -v; [ "$output" = $'php\n-v' ]; }
@test "a flag goes to the image's own binary" {
  LARAOCI_DEFAULT_BINARY=php-fpm run bin/entrypoint.sh -t
  [ "$output" = $'php-fpm\n-t' ]
}
@test "every variable in the spec is refused when empty" {
  names=$(sed -n '/^| Variable *| Default/,/^$/s/^| `\([A-Z_]*\)`.*/\1/p' docs/spec.md)
  [ "$(wc -l <<<"$names")" -ge 19 ]
  for name in $names; do
    run env "$name=" bin/entrypoint.sh php
    [ "$status" -eq 1 ]
    [[ "$output" == *"set but empty: $name."* ]]
  done
}
@test "reports all empty variables at once" {
  PHP_MEMORY_LIMIT='' PHP_FPM_PM='' run bin/entrypoint.sh php
  [[ "$output" == *"set but empty: PHP_MEMORY_LIMIT PHP_FPM_PM."* ]]
}
