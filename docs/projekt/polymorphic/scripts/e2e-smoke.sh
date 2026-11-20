#!/usr/bin/env bash
set -euo pipefail
PORT="${POLY_API_PORT:-8799}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
POLY_API_PORT="$PORT" POLY_DURABLE=memory npx tsx src/server/hosted.ts >/tmp/poly-e2e-api.log 2>&1 &
PID=$!
cleanup() { kill "$PID" 2>/dev/null || true; }
trap cleanup EXIT
for i in $(seq 1 40); do
  curl -sf "http://127.0.0.1:$PORT/health/live" >/dev/null && break
  sleep 0.25
done
curl -sf "http://127.0.0.1:$PORT/" | grep -q 'Hosted shell'
curl -sf -X POST "http://127.0.0.1:$PORT/workspaces/ws_demo/sessions/demo-admin" | grep -q sessionId
curl -sf "http://127.0.0.1:$PORT/workspaces/ws_demo/pcs/manifest" | grep -q '"pcsVersion"'
curl -sf "http://127.0.0.1:$PORT/workspaces/ws_demo/offers" | grep -q pilot-monthly
npx tsx src/pcs/pcs-replay.smoke.ts
npx tsx src/g2/dogfood-cli.ts --port "$PORT"
npx tsx src/g2/forbidden-diff-cli.ts --port "$PORT"
npx tsx src/g2/cost-baseline-cli.ts --port "$PORT"
npx tsx src/g3/offers.smoke.ts
npx tsx src/g3/partner-funnel.smoke.ts
echo e2e-smoke OK
