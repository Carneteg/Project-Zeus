#!/usr/bin/env bash
# Full G2 pack against a running API (or starts hosted briefly).
set -euo pipefail
PORT="${POLY_API_PORT:-$((18000 + RANDOM % 1000))}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
STARTED=0
if ! curl -sf "http://127.0.0.1:$PORT/health/live" >/dev/null 2>&1; then
  POLY_API_PORT="$PORT" POLY_DURABLE=memory npx tsx src/server/hosted.ts >/tmp/poly-g2-pack.log 2>&1 &
  PID=$!
  STARTED=1
  cleanup() { kill "$PID" 2>/dev/null || true; }
  trap cleanup EXIT
  for i in $(seq 1 40); do
    curl -sf "http://127.0.0.1:$PORT/health/live" >/dev/null && break
    sleep 0.25
  done
fi
npx tsx src/g2/dogfood-cli.ts --port "$PORT"
npx tsx src/g2/forbidden-diff-cli.ts --port "$PORT"
npx tsx src/g2/cost-baseline-cli.ts --port "$PORT"
npx tsx src/g2/discovery-fill-cli.ts --port "$PORT"
echo "g2-pack OK (port=$PORT started=$STARTED)"
