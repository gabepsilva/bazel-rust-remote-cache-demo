#!/usr/bin/env bash
set -euo pipefail

CACHE_IP="${1:?usage: run-demo.sh CACHE_IP}"
REMOTE="http://${CACHE_IP}:8080"
COMMON=(--remote_cache="$REMOTE" --remote_upload_local_results=true --remote_download_outputs=all)

echo '== Cold build: local outputs and remote cache are cleared separately before this run =='
/usr/bin/time -f 'WALL_SECONDS=%e' bazel test //src:all "${COMMON[@]}" --show_timestamps

echo
echo '== Warm build: remove local outputs, retain remote cache =='
bazel clean --expunge >/dev/null
/usr/bin/time -f 'WALL_SECONDS=%e' bazel test //src:all "${COMMON[@]}" --show_timestamps

echo
echo '== Cache health =='
curl -fsS "${REMOTE}/status"

