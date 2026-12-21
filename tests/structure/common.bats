#!/usr/bin/env bats
# These hold for every image we publish.
load helper

@test "runs as laravel, 1000:1000" { [ "$(inside id)" = "uid=1000(laravel) gid=1000(laravel) groups=1000(laravel)" ]; }
@test "tini is PID 1" { [ "$(inside cat /proc/1/comm)" = tini ]; }
@test "the working directory belongs to laravel" {
  [ "$(inside stat -c '%n %U:%G %a' "$(inside pwd)")" = "/var/www/html laravel:laravel 755" ]
}
@test "laravel can write nowhere else in the image" {
  found=$(inside find / -xdev -writable ! -type l ! -path '/proc/*' ! -path '/home/laravel*' 2>/dev/null | sort)
  [ "$found" = $'/run/lock\n/tmp\n/var/tmp\n/var/www/html' ] || { echo "found: $found"; return 1; }
}
@test "no program can switch to another user" {
  run docker exec -u 0 "$CONTAINER" find / -xdev -type f -perm /6000
  [ "$status" -eq 0 ]; [ -z "$output" ]
}
@test "no compiler, build tools or Ghostscript" {
  [ "$NAME" != builder ] || skip "builder is for build stages"
  absent "$IMAGE"
}
@test "PHP is the version it should be" {
  [[ "$(inside php -r 'echo PHP_VERSION;')" == "$PHP_VERSION".* ]]
  [ "$(inside php -r 'echo PHP_VERSION;')" = "$(inside printenv PHP_VERSION)" ]
}
@test "PHP starts without warnings" {
  run --separate-stderr inside php -d display_startup_errors=1 -d error_log= -m
  [ "$status" -eq 0 ]; [ -z "$stderr" ]
}
@test "all extensions are loaded" {
  loaded=$(inside php -m | tr '[:upper:]' '[:lower:]' | sed 's/^zend //')
  for name in $(yq '.extensions.core[]' config/images.yml) posix; do
    grep -qxF "$name" <<<"$loaded" || { echo "missing: $name"; return 1; }
  done
}
@test "GD reads and writes the five web formats" {
  run inside php <<'PHP'
<?php foreach (['jpeg', 'png', 'gif', 'webp', 'avif'] as $f) {
  ("image$f")(imagecreatetruecolor(40, 30), "/tmp/a.$f");
  echo imagesx(("imagecreatefrom$f")("/tmp/a.$f")), ' ';
}
PHP
  [ "$output" = "40 40 40 40 40 " ]
}
@test "every PHP variable changes its setting" {
  run settings \
    -e PHP_MEMORY_LIMIT=99M -e PHP_MAX_EXECUTION_TIME=11 \
    -e PHP_UPLOAD_MAX_FILESIZE=12M -e PHP_POST_MAX_SIZE=13M \
    -e PHP_OPCACHE_ENABLE=0 -e PHP_OPCACHE_VALIDATE_TIMESTAMPS=1 \
    -e PHP_OPCACHE_MEMORY_CONSUMPTION=64 -e PHP_OPCACHE_MAX_ACCELERATED_FILES=5000
  has memory_limit 99M
  has max_execution_time 11
  has upload_max_filesize 12M
  has post_max_size 13M
  has opcache.enable Off
  has opcache.validate_timestamps On
  has opcache.memory_consumption 64
  has opcache.max_accelerated_files 5000
}
@test "the fixed PHP settings" {
  run settings
  has expose_php Off
  has display_errors Off
  has log_errors On
  has date.timezone UTC
  has realpath_cache_size 4096K
  has realpath_cache_ttl 600
  has opcache.enable_cli On
  has opcache.interned_strings_buffer 16
  has opcache.jit disable
}
@test "a set but empty variable stops the container" {
  run docker run --rm -e PHP_MEMORY_LIMIT= "$IMAGE" php -v
  [ "$status" -eq 1 ]; [[ "$output" == *"set but empty: PHP_MEMORY_LIMIT."* ]]
}
@test "errors go to stderr" {
  run --separate-stderr docker run --rm "$IMAGE" php -r 'error_log("hello");'
  [ -z "$output" ]; [[ "$stderr" == *hello* ]]
}
@test "works on a read-only filesystem" {
  run docker run --rm --read-only "$IMAGE" php -r 'echo "fine";'
  [ "$output" = fine ]
}
@test "upstream's FPM settings are still there" {
  run inside php-fpm -tt
  for line in 'daemonize = no' 'clear_env = no' 'catch_workers_output = yes' \
    'decorate_workers_output = no' 'error_log = /proc/self/fd/2'; do
    grep -qF "$line" <<<"$output" || { echo "missing: $line"; return 1; }
  done
}
