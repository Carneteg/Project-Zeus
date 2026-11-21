/**
 * Partner stage HTTP: 200 transition + 404 missing.
 * Usage: POLY_API_PORT=… npx tsx src/g3/partner-stage-http.smoke.ts
 */
const port = Number(process.env.POLY_API_PORT ?? 8787);
const base = `http://127.0.0.1:${port}`;

async function mintAdmin(): Promise<Record<string, string>> {
  const mint = await fetch(`${base}/workspaces/ws_demo/sessions/demo`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ persona: "admin" }),
  });
  if (!mint.ok) throw new Error(`mint ${mint.status}`);
  const body = (await mint.json()) as { principal: { sessionId: string } };
  return {
    "content-type": "application/json",
    authorization: `Bearer ${body.principal.sessionId}`,
  };
}

async function main() {
  const headers = await mintAdmin();
  const create = await fetch(`${base}/workspaces/ws_demo/partners`, {
    method: "POST",
    headers,
    body: JSON.stringify({ name: "HTTP Stage", domain: "booking" }),
  });
  if (!create.ok) throw new Error(`create ${create.status}`);
  const created = (await create.json()) as {
    partner?: { id?: string };
  } | null;
  const id = created?.partner?.id;
  if (!id) throw new Error("partner id missing in response");

  const ok = await fetch(`${base}/workspaces/ws_demo/partners/${id}/stage`, {
    method: "POST",
    headers,
    body: JSON.stringify({ stage: "screened" }),
  });
  if (!ok.ok) throw new Error(`stage ${ok.status}`);

  const missing = await fetch(
    `${base}/workspaces/ws_demo/partners/partner_missing/stage`,
    {
      method: "POST",
      headers,
      body: JSON.stringify({ stage: "declined" }),
    },
  );
  if (missing.status !== 404) {
    throw new Error(`expected 404 got ${missing.status}`);
  }
  const body = (await missing.json()) as { error?: { code?: string } };
  if (body.error?.code !== "PARTNER_NOT_FOUND") {
    throw new Error(`bad error code ${JSON.stringify(body)}`);
  }

  console.log(
    JSON.stringify(
      { g3: "partner-stage-http-smoke", partnerId: id, exit: "ok" },
      null,
      2,
    ),
  );
}

void main();
