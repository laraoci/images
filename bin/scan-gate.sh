#!/usr/bin/env bash
# The release gate (docs/spec.md §9.2): any CRITICAL or HIGH vulnerability with
# a fix available fails. Exceptions live in .trivyignore.yaml, each with an end date.
# Usage: scan-gate.sh <image reference> <platform> <report file>
set -euo pipefail
# shellcheck source=bin/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

[ $# -eq 3 ] || fail "usage: scan-gate.sh <image reference> <platform> <report file>" 2
ref=$1 platform=$2 report=$3

trivy image --quiet --scanners vuln --severity CRITICAL,HIGH --ignore-unfixed \
  --ignorefile "$root/.trivyignore.yaml" --platform "$platform" \
  --format json --output "$report" "$ref"

findings=$(jq -r '[.Results[]? | .Vulnerabilities[]?
  | "\(.Severity) \(.VulnerabilityID) \(.PkgName) \(.InstalledVersion), fixed in \(.FixedVersion)"]
  | unique | .[]' "$report")
if [ -n "$findings" ]; then
  echo "$ref ($platform) has fixable findings:" >&2
  echo "$findings" >&2
  exit 1
fi
echo "$ref ($platform): no fixable CRITICAL or HIGH"
