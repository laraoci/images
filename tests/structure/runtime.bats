#!/usr/bin/env bats
load helper

config_of() { docker image inspect --format "$2" "$1"; }

@test "no ImageMagick" { run ! inside sh -c 'ls -d /etc/ImageMagick* /usr/lib/*/libMagick*'; }
@test "everything is in one layer" { [ "$(docker history --format '{{.Size}}' "$IMAGE" | grep -vc '^0B$')" -eq 1 ]; }
@test "upstream's settings are repeated exactly" {
  base=$(yq ".php[\"$PHP_VERSION\"].base" config/images.yml)
  docker pull --quiet "$base"
  env_of() { config_of "$1" '{{range .Config.Env}}{{println .}}{{end}}' | tr -s '[:blank:]' ' ' | sort; }
  # These four only matter while upstream builds PHP itself.
  expected=$(env_of "$base" | grep -vE '^(GPG_KEYS|PHP_URL|PHP_ASC_URL|PHP_SHA256)=')
  missing=$(comm -23 <(echo "$expected") <(env_of "$IMAGE"))
  [ -z "$missing" ] || { echo "missing: $missing"; return 1; }
}
@test "the labels name the real base" {
  base=$(yq ".php[\"$PHP_VERSION\"].base" config/images.yml)
  run config_of "$IMAGE" '{{index .Config.Labels "org.opencontainers.image.base.name"}}@{{index .Config.Labels "org.opencontainers.image.base.digest"}}'
  [ "$output" = "docker.io/library/$base" ]
}
@test "the default limits" {
  run settings
  has memory_limit 256M
  has max_execution_time 30
  has upload_max_filesize 16M
  has post_max_size 16M
  has opcache.enable On
  has opcache.validate_timestamps Off
  has opcache.memory_consumption 192
  has opcache.max_accelerated_files 20000
}
@test "a flag goes to php, not php-fpm" { run docker run --rm "$IMAGE" -v; [[ "$output" == *"(cli)"* ]]; }

@test "adding apcu works and leaves no compiler" {
  extend apcu
  [ "$(docker run --rm "$IMAGE-apcu" php -r 'echo extension_loaded("apcu");')" = 1 ]
  absent "$IMAGE-apcu"
  docker run --rm "$IMAGE-apcu" jq --version
}
@test "adding imagick allows the web formats and nothing else" {
  extend imagick
  absent "$IMAGE-imagick"
  run docker run --rm "$IMAGE-imagick" sh -c 'test -w /etc/ImageMagick-7/policy.xml'
  [ "$status" -eq 1 ]
  run docker run --rm -i "$IMAGE-imagick" php < tests/structure/imagick.php
  echo "$output"
  [ "$status" -eq 0 ]
}
@test "a failed extension stops the build" { run ! extend no_such_extension; }
