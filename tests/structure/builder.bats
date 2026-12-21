#!/usr/bin/env bats
load helper

@test "the build tools are there" {
  for tool in composer git unzip node npm npx python3 gcc g++ make; do
    inside sh -c "command -v $tool" || { echo "missing: $tool"; return 1; }
  done
}
@test "npm starts without warnings" {
  run --separate-stderr inside npm config list
  [ "$status" -eq 0 ]; [ -z "$stderr" ]
}
@test "512 MB of memory by default" { [ "$(inside php -r 'echo ini_get("memory_limit");')" = 512M ]; }
@test "laravel can write to both caches" {
  inside sh -c 'touch "$COMPOSER_HOME/a" "$NPM_CONFIG_CACHE/a"'
}
@test "an npm package with native code builds without a download" {
  # A tiny C module. No network: the Node headers must come from the image.
  run docker run --rm -i --network none "$IMAGE" sh -e <<'SH'
cd "$(mktemp -d)"
echo '{"name": "addon", "version": "1.0.0"}' > package.json
echo '{"targets": [{"target_name": "addon", "sources": ["addon.c"]}]}' > binding.gyp
cat > addon.c <<'C'
#include <node_api.h>
static napi_value init(napi_env env, napi_value exports) {
  napi_value answer;
  napi_create_int32(env, 42, &answer);
  return answer;
}
NAPI_MODULE(addon, init)
C
npm install --no-audit --no-fund >&2
node -p 'require("./build/Release/addon")'
SH
  [ "$status" -eq 0 ]; [ "${lines[-1]}" = 42 ]
}
@test "adding an extension keeps the build tools" {
  extend apcu
  docker run --rm "$IMAGE-apcu" sh -c 'gcc --version && node --version && git --version && php -r "exit((int) ! extension_loaded(\"apcu\"));"'
}
