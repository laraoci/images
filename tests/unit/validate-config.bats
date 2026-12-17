#!/usr/bin/env bats
load helper

rejects() { # <expected message>
  run bin/validate-config.sh
  [ "$status" -eq 1 ]
  [[ "$output" == *"$1"* ]]
}

@test "the committed config is valid" {
  run bin/validate-config.sh
  [ "$status" -eq 0 ]; [ -z "$output" ]
}
@test "unquoted PHP version" {
  sed 's/"8\.3"/8.10/' config/images.yml > "$BATS_TEST_TMPDIR/images.yml"
  export LARAOCI_CONFIG="$BATS_TEST_TMPDIR/images.yml"
  rejects "php: version 8.10 must be quoted"
}
@test "unknown status" { config_with '.php["8.3"].status = "eol"'; rejects "php.8.3: status must be supported or deprecated"; }
@test "deprecated needs a date" { config_with '.php["8.3"].status = "deprecated"'; rejects "php.8.3: deprecated_on must be a YYYY-MM-DD date"; }
@test "deprecated with a date is fine" {
  config_with '.php["8.3"] = {"status": "deprecated", "deprecated_on": "2027-12-31"}'
  run bin/validate-config.sh; [ "$status" -eq 0 ]
}
@test "no default" { config_with 'del(.php["8.5"].default)'; rejects "php: exactly one version must be default, found 0"; }
@test "two defaults" { config_with '.php["8.4"].default = true'; rejects "php: exactly one version must be default, found 2"; }
@test "the default must be supported" {
  config_with '.php["8.5"] += {"status": "deprecated", "deprecated_on": "2027-12-31"}'
  rejects "php.8.5: the default version must be supported"
}
@test "unknown parent" { config_with '.images.queue.parent = "nope"'; rejects "images.queue: unknown parent nope"; }
@test "parent loop" { config_with '.images.runtime.parent = "queue"'; rejects "images: parent loop"; }
@test "every image needs a budget entry" { config_with 'del(.size_budgets.fpm)'; rejects "size_budgets.fpm: missing"; }
@test "a budget is null or a positive whole number" { config_with '.size_budgets.fpm = "big"'; rejects "size_budgets.fpm: must be null or a positive whole number"; }
@test "reports all errors at once" {
  config_with '.images.queue.parent = "nope" | del(.size_budgets.fpm)'
  run bin/validate-config.sh
  [ "${#lines[@]}" -eq 2 ]
}
@test "a supported version needs a base" { config_with 'del(.php["8.3"].base)'; rejects "php.8.3: base must look like php:8.3.N-fpm-trixie@sha256:<digest>"; }
@test "the base must match the PHP version" { config_with '.php["8.3"].base = .php["8.4"].base'; rejects "php.8.3: base must look like"; }
@test "the base must match the Debian release" { config_with '.php["8.3"].debian = "forky"'; rejects "php.8.3: base must look like php:8.3.N-fpm-forky"; }
@test "the base must have a digest" { config_with '.php["8.3"].base = "php:8.3.37-fpm-trixie"'; rejects "php.8.3: base must look like"; }
