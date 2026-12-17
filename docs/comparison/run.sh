#!/usr/bin/env bash
# Check what serversideup/php does on the points in docs/spec.md section 1.1.
# Needs Docker. Takes about three minutes. Cleans up its containers and volumes.
set -uo pipefail

fpm=${1:-serversideup/php:8.5-fpm}
cli=${2:-serversideup/php:8.5-cli}
work=$(mktemp -d)
cleanup() {
  docker rm -fv cmp-ro cmp-sched
  docker rmi cmp-imagick
  rm -rf "$work"
} >/dev/null 2>&1
trap cleanup EXIT

title() { printf '\n## %s\n' "$1"; }

title "Images"
date -u +%F
for image in "$fpm" "$cli"; do
  docker pull -q "$image" >/dev/null
  docker image inspect -f '{{index .RepoDigests 0}}' "$image"
done

title "1. Build tools in the image"
docker run --rm --user root --entrypoint sh "$fpm" -c \
  'for t in gcc cc make composer install-php-extensions; do
     printf "%s: " $t; command -v $t || echo no; done'

title "2. Config files the app user can write"
docker run --rm --entrypoint sh "$fpm" -c \
  'id -un; find /usr/local/etc /etc -writable ! -type l 2>/dev/null'

title "3. Read-only root filesystem"
docker run -d --name cmp-ro --read-only --tmpfs /tmp \
  -e PHP_MEMORY_LIMIT=99M "$fpm" >/dev/null
sleep 5
docker logs cmp-ro 2>&1 | tail -n 8
docker exec cmp-ro php -r 'echo "memory_limit: ", ini_get("memory_limit"), "\n";'
docker inspect -f 'state: {{.State.Status}}' cmp-ro

title "4. Scheduler stopped during a 12 second task"
docker pull -q composer:2 >/dev/null
docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp -v "$work:/work:z" -w /work \
  composer:2 create-project --quiet --no-interaction laravel/laravel app
cat > "$work/app/routes/console.php" <<'PHP'
<?php
use Illuminate\Support\Facades\Schedule;
Schedule::call(function () {
    error_log('TASK start');
    sleep(12);
    error_log('TASK end');
})->everyMinute()->name('slow');
PHP
chmod -R a+rwX "$work/app"
grep -m1 'VERSION = ' "$work/app/vendor/laravel/framework/src/Illuminate/Foundation/Application.php"
docker run -d --name cmp-sched --stop-signal SIGTERM -e CACHE_STORE=array \
  -v "$work/app:/var/www/html:z" "$cli" php artisan schedule:work >/dev/null
until [[ $(docker logs cmp-sched 2>&1) == *"TASK start"* ]]; do sleep 1; done
sleep 4
start=$(date +%s)
docker stop -t 40 cmp-sched >/dev/null
docker logs cmp-sched 2>&1 | grep -o 'TASK [a-z]*'
docker inspect -f 'exit code: {{.State.ExitCode}}' cmp-sched
echo "seconds to stop: $(($(date +%s) - start))"

title "5. ImageMagick"
printf 'included: '
docker run --rm --entrypoint php "$fpm" -r 'echo extension_loaded("imagick") ? "yes" : "no", "\n";'
docker build -q -t cmp-imagick - >/dev/null <<EOF
FROM $fpm
USER root
RUN install-php-extensions imagick
USER www-data
EOF
cat > "$work/read.php" <<'PHP'
<?php
file_put_contents('/tmp/a.svg', '<svg xmlns="http://www.w3.org/2000/svg" width="9" height="9"/>');
file_put_contents('/tmp/a.ps', "%!PS-Adobe-3.0\n%%BoundingBox: 0 0 9 9\nshowpage\n");
foreach (['svg', 'ps'] as $type) {
    try {
        new Imagick("/tmp/a.$type");
        echo "$type: read\n";
    } catch (Throwable $e) {
        echo "$type: refused, ", substr($e->getMessage(), 0, 80), "\n";
    }
}
PHP
chmod -R a+rX "$work"
docker run --rm --entrypoint sh -v "$work/read.php:/read.php:ro,z" cmp-imagick -c \
  'php /read.php; printf "ghostscript: "; command -v gs || echo no'

title "6. Compressed size in MB"
for image in "$fpm" "$cli" cmp-imagick; do
  printf '%s: ' "$image"
  docker save "$image" | gzip -6 | wc -c | awk '{ printf "%.1f\n", $1 / 1e6 }'
done
