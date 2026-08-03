#!/usr/bin/env bash
set -euo pipefail

# Run on the Proxmox host. This script is deliberately scoped to two explicit IDs.
SOURCE_ID="4000"
DEV_ID="120"
CACHE_ID="121"
DEV_NAME="bazel-demo-dev"
CACHE_NAME="bazel-demo-cache"
STORAGE="fast-safe-zvol"
NODE="chrysler"
DEV_IP="${DEV_IP:-10.10.0.191}"
CACHE_IP="${CACHE_IP:-10.10.0.198}"
GATEWAY="${GATEWAY:-10.10.0.1}"
MANIFEST="${1:-$HOME/bazel-demo-vms.env}"

die() { echo "ERROR: $*" >&2; exit 1; }

created=()
rollback() {
  status=$?
  if (( status != 0 )); then
    for id in "${created[@]}"; do
      qm stop "$id" --skiplock 1 >/dev/null 2>&1 || true
      qm destroy "$id" --purge 1 >/dev/null 2>&1 || true
    done
  fi
  exit "$status"
}
trap rollback EXIT

[[ "$(hostname)" == "$NODE" ]] || die "must run on Proxmox node $NODE"
qm config "$SOURCE_ID" >/dev/null || die "source template $SOURCE_ID not found"
[[ "$(qm config "$SOURCE_ID" | awk '$1 == "template:" {print $2}')" == "1" ]] || die "$SOURCE_ID is not a template"

for id in "$DEV_ID" "$CACHE_ID"; do
  [[ "$id" != "$SOURCE_ID" ]] || die "refusing to use template ID"
  ! qm status "$id" >/dev/null 2>&1 || die "VM ID $id already exists"
done

for name in "$DEV_NAME" "$CACHE_NAME"; do
  ! qm list | awk 'NR > 1 {print $2}' | grep -Fxq "$name" || die "VM name $name already exists"
done

for ip in "$DEV_IP" "$CACHE_IP"; do
  ! ping -c 1 -W 1 "$ip" >/dev/null 2>&1 || die "IP address $ip appears to be in use"
done

qm clone "$SOURCE_ID" "$DEV_ID" --full 1 --name "$DEV_NAME" --target "$NODE" --storage "$STORAGE"
created+=("$DEV_ID")
qm clone "$SOURCE_ID" "$CACHE_ID" --full 1 --name "$CACHE_NAME" --target "$NODE" --storage "$STORAGE"
created+=("$CACHE_ID")
qm set "$DEV_ID" --cores 4 --memory 8192 --agent enabled=1 --ipconfig0 "ip=${DEV_IP}/20,gw=${GATEWAY}"
qm set "$CACHE_ID" --cores 2 --memory 4096 --agent enabled=1 --ipconfig0 "ip=${CACHE_IP}/20,gw=${GATEWAY}"
qm start "$DEV_ID"
qm start "$CACHE_ID"

umask 077
cat >"$MANIFEST" <<EOF
DEV_ID=$DEV_ID
CACHE_ID=$CACHE_ID
DEV_NAME=$DEV_NAME
CACHE_NAME=$CACHE_NAME
SOURCE_ID=$SOURCE_ID
NODE=$NODE
DEV_IP=$DEV_IP
CACHE_IP=$CACHE_IP
GATEWAY=$GATEWAY
EOF
echo "Created only $DEV_ID and $CACHE_ID; manifest: $MANIFEST"
trap - EXIT
