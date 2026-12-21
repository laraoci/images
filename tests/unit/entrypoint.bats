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

# The preload flags, each on its own line like the rest of the output.
P=$'-d\nopcache.preload=/p.php\n-d\nopcache.preload_user=laravel'

@test "no preload without a script" {
  LARAOCI_PRELOAD_FORCE=1 run bin/entrypoint.sh php-fpm
  [ "$output" = php-fpm ]
}
@test "an empty script name means no preload" {
  PHP_OPCACHE_PRELOAD='' run bin/entrypoint.sh php-fpm
  [ "$output" = php-fpm ]
}
@test "php-fpm preloads" {
  PHP_OPCACHE_PRELOAD=/p.php run bin/entrypoint.sh php-fpm -F
  [ "$output" = "php-fpm"$'\n'"$P"$'\n'"-F" ]
}
@test "a flag on the fpm image preloads too" {
  LARAOCI_DEFAULT_BINARY=php-fpm PHP_OPCACHE_PRELOAD=/p.php run bin/entrypoint.sh -F
  [ "$output" = "php-fpm"$'\n'"$P"$'\n'"-F" ]
}
@test "php preloads only when LARAOCI_PRELOAD_FORCE is 1" {
  PHP_OPCACHE_PRELOAD=/p.php run bin/entrypoint.sh php artisan queue:work
  [ "$output" = $'php\nartisan\nqueue:work' ]
  PHP_OPCACHE_PRELOAD=/p.php LARAOCI_PRELOAD_FORCE=true run bin/entrypoint.sh php artisan queue:work
  [ "$output" = $'php\nartisan\nqueue:work' ]
  PHP_OPCACHE_PRELOAD=/p.php LARAOCI_PRELOAD_FORCE=1 run bin/entrypoint.sh php artisan queue:work
  [ "$output" = "php"$'\n'"$P"$'\n'"artisan"$'\n'"queue:work" ]
}
@test "other commands never preload" {
  PHP_OPCACHE_PRELOAD=/p.php LARAOCI_PRELOAD_FORCE=1 run bin/entrypoint.sh sh -c true
  [ "$output" = $'sh\n-c\ntrue' ]
}
