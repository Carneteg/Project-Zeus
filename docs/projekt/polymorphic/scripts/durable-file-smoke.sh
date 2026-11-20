#!/usr/bin/env bash
# File durable: checkpoint → kill → reload → version advanced.
set -euo pipefail
PORT="${POLY_API_PORT:-$((18000 + RANDOM % 1000))}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DATA="$(mktemp -d /tmp/poly-durable-XXXX)"
cd "$ROOT"
POLY_API_PORT="$PORT" POLY_DATA_DIR="$DATA" npx tsx src/server/http-api.ts >/tmp/poly-durable-a.log 2>&1 &
PID=$!
cleanup() { kill "$PID" 2>/dev/null || true; rm -rf "$DATA"; }
trap cleanup EXIT
for i in $(seq 1 40); do
  curl -sf "http://127.0.0.1:$PORT/health/live" >/dev/null && break
  sleep 0.2
done
V1=$(curl -sf -X POST "http://127.0.0.1:$PORT/workspaces/ws_demo/durable/checkpoint" | python3 -c 'import sys,json; print(json.load(sys.stdin)["version"])')
kill "$PID"
wait "$PID" 2>/dev/null || true
POLY_API_PORT="$PORT" POLY_DATA_DIR="$DATA" npx tsx src/server/http-api.ts >/tmp/poly-durable-b.log 2>&1 &
PID=$!
for i in $(seq 1 40); do
  curl -sf "http://127.0.0.1:$PORT/health/live" >/dev/null && break
  sleep 0.2
done
V2=$(curl -sf -X POST "http://127.0.0.1:$PORT/workspaces/ws_demo/durable/checkpoint" | python3 -c 'import sys,json; print(json.load(sys.stdin)["version"])')
test "$V1" -ge 1
test "$V2" -gt "$V1"
echo "durable-file-smoke OK v1=$V1 v2=$V2 data=$DATA"
# keep DATA until trap; ok
