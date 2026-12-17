#!/usr/bin/env bash
# Check config/images.yml. Prints every problem, one per line.
set -euo pipefail
# shellcheck source=bin/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

json=$(config_json) || fail "cannot read $config"

# YAML reads an unquoted 8.10 as a number, which is the same as 8.1.
errors=$(yq '.php | keys | .[] | select(tag != "!!str") | "php: version " + . + " must be quoted"' "$config")

errors+=$'\n'$(jq -r '
  . as $c
  | (.php | to_entries[] | .key as $v | .value
      | (select(.status != "supported" and .status != "deprecated")
          | "php.\($v): status must be supported or deprecated"),
        (select(.status == "deprecated")
          | select((.deprecated_on // "") | test("^[0-9]{4}-[0-9]{2}-[0-9]{2}$") | not)
          | "php.\($v): deprecated_on must be a YYYY-MM-DD date"),
        (select(.status == "supported")
          | (.debian // $c.defaults.debian) as $debian
          | select((.base // "")
              | (startswith("php:\($v).") and test("^php:[0-9.]+-fpm-\($debian)@sha256:[0-9a-f]{64}$")) | not)
          | "php.\($v): base must look like php:\($v).N-fpm-\($debian)@sha256:<digest>"),
        (select(.default == true and .status != "supported")          | "php.\($v): the default version must be supported")),
    ([.php[] | select(.default == true)] | length | select(. != 1)
      | "php: exactly one version must be default, found \(.)"),
    (.images | to_entries[] | .key as $image | .value.parent // empty
      | . as $parent | select($c.images | has($parent) | not)
      | "images.\($image): unknown parent \($parent)"),
    (.images | keys_unsorted[] as $image
      | if $c.size_budgets | has($image) | not then
          "size_budgets.\($image): missing"
        elif $c.size_budgets[$image]
          | . == null or (type == "number" and . > 0 and . == floor) then empty
        else "size_budgets.\($image): must be null or a positive whole number" end)
' <<<"$json")

if [[ $errors != *"unknown parent"* ]] && ! ordered_images >/dev/null; then
  errors+=$'\nimages: parent loop'
fi

errors=$(sed '/^$/d' <<<"$errors")
[ -z "$errors" ] || fail "$errors"
