#!/usr/bin/env bash
set -euo pipefail

MANIFEST="${1:-$HOME/bazel-demo-vms.env}"
[[ -r "$MANIFEST" ]] || { echo "ERROR: manifest not found: $MANIFEST" >&2; exit 1; }
# shellcheck disable=SC1090
source "$MANIFEST"
[[ "${SOURCE_ID:-}" == "4000" ]] || { echo "ERROR: invalid manifest" >&2; exit 1; }

for id in "$DEV_ID" "$CACHE_ID"; do
  [[ "$id" =~ ^(120|121)$ ]] || { echo "ERROR: refusing unexpected VM ID $id" >&2; exit 1; }
  expected_name="$DEV_NAME"
  [[ "$id" == "$CACHE_ID" ]] && expected_name="$CACHE_NAME"
  actual_name="$(qm config "$id" 2>/dev/null | awk '$1 == "name:" {print $2}')"
  [[ "$actual_name" == "$expected_name" ]] || { echo "ERROR: VM $id is not the expected demo VM" >&2; exit 1; }
  qm stop "$id" --skiplock 1 || true
  qm destroy "$id" --purge 1
done
echo "Destroyed only the manifest-listed demo VMs."
