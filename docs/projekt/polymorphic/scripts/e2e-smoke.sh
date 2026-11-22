#!/usr/bin/env bash
set -euo pipefail
PORT="${POLY_API_PORT:-$((18000 + RANDOM % 1000))}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
POLY_API_PORT="$PORT" POLY_DURABLE=memory POLY_DEMO_ALLOW_ADMIN_MINT=1 npx tsx src/server/hosted.ts >/tmp/poly-e2e-api.log 2>&1 &
SERVER_PID=$!
cleanup() { kill "$SERVER_PID" 2>/dev/null || true; }
trap cleanup EXIT
for i in $(seq 1 40); do
  curl -sf "http://127.0.0.1:$PORT/health/live" >/dev/null && break
  sleep 0.25
done
curl -sf "http://127.0.0.1:$PORT/" | grep -q 'Hosted shell'
SID=$(curl -sf -X POST "http://127.0.0.1:$PORT/workspaces/ws_demo/sessions/demo-admin" \
  | python3 -c 'import sys,json; print(json.load(sys.stdin)["principal"]["sessionId"])')
test -n "$SID"
curl -sf -H "authorization: Bearer ${SID}" "http://127.0.0.1:$PORT/workspaces/ws_demo/pcs/manifest" | grep -q '"pcsVersion"'
curl -sf -H "authorization: Bearer ${SID}" "http://127.0.0.1:$PORT/workspaces/ws_demo/offers" | grep -q pilot-monthly
CODE=$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$PORT/workspaces/ws_demo/offers")
test "$CODE" = "401"
npx tsx src/pcs/pcs-replay.smoke.ts
# HTTP pcs verify roundtrip
REPLAY=$(curl -sf -X POST "http://127.0.0.1:$PORT/workspaces/ws_demo/intent-sessions" \
  -H "authorization: Bearer ${SID}" \
  -H 'content-type: application/json' \
  -d '{"requestId":"e2e_verify","input":"pcs verify","mode":"CORRECT","clientCapabilities":["dna:patch","llm"]}' \
  | python3 -c 'import sys,json; print(json.dumps(json.load(sys.stdin)["replay"]))')
echo "$REPLAY" | curl -sf -X POST "http://127.0.0.1:$PORT/workspaces/ws_demo/pcs/verify" \
  -H "authorization: Bearer ${SID}" \
  -H 'content-type: application/json' -d @- | grep -q '"ok": true'
npx tsx src/g2/dogfood-cli.ts --port "$PORT"
npx tsx src/g2/forbidden-diff-cli.ts --port "$PORT"
npx tsx src/g2/cost-baseline-cli.ts --port "$PORT"
npx tsx src/g3/offers.smoke.ts
npx tsx src/g3/partner-funnel.smoke.ts
npx tsx src/g3/partner-stage.smoke.ts
POLY_API_PORT="$PORT" npx tsx src/g3/partner-stage-http.smoke.ts
POLY_DEMO_ALLOW_ADMIN_MINT=1 npx tsx src/runtime-server/guide-align.smoke.ts
# partner stage (declined counted)
PARTNER_ID=$(curl -sf -X POST "http://127.0.0.1:$PORT/workspaces/ws_demo/partners" \
  -H "authorization: Bearer ${SID}" \
  -H 'content-type: application/json' \
  -d '{"name":"E2E Partner","domain":"booking"}' | python3 -c 'import sys,json; print(json.load(sys.stdin)["partner"]["id"])')
curl -sf -X POST "http://127.0.0.1:$PORT/workspaces/ws_demo/partners/${PARTNER_ID}/stage" \
  -H "authorization: Bearer ${SID}" \
  -H 'content-type: application/json' \
  -d '{"stage":"declined"}' | grep -q '"declined": 1'
# session revoke
ADMIN_SID=$(curl -sf -X POST "http://127.0.0.1:$PORT/workspaces/ws_demo/sessions/demo-admin" | python3 -c 'import sys,json; print(json.load(sys.stdin)["principal"]["sessionId"])')
curl -sf -X POST "http://127.0.0.1:$PORT/workspaces/ws_demo/sessions/revoke" -H "authorization: Bearer ${ADMIN_SID}" | grep -q '"revoked": true'
CODE=$(curl -s -o /dev/null -w '%{http_code}' -H "authorization: Bearer ${ADMIN_SID}" "http://127.0.0.1:$PORT/workspaces/ws_demo/sessions/me")
test "$CODE" = "401"
echo e2e-smoke OK
