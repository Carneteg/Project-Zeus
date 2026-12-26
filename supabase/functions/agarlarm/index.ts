// Bara de här rubrikerna får följa med i mejlet; allt annat från databasen utelämnas.
const ORSAKER = [
  "Akut larm i Zeus",
  "GitHub-vakten har stannat",
  "Timsvepet har stannat",
];

// SHA-256 av ringnyckeln: 32 slumpade byte som databasen skapade i Vault (posten service_role_key,
// namnet är låst i zeus_ring_476). Den kan bara utlösa det här anropet. Tjänsterollens nyckel
// lämnar aldrig Edge och godtas inte här. Byts nyckeln i Vault byts summan här.
const RINGNYCKEL_SHA256 =
  "4d3203af7b1b3cd83106e61994ca31a0677e72265d029fb5df436e24e804e462";

async function sha256(text: string) {
  const summa = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(text),
  );
  return Array.from(
    new Uint8Array(summa),
    (b) => b.toString(16).padStart(2, "0"),
  ).join("");
}

// Inga mottagare, länkar eller fria texter från anropet eller notiserna.
export async function agarlarm(
  req: Request,
  env = (key: string) => Deno.env.get(key),
  send = fetch,
  ringnyckel = RINGNYCKEL_SHA256,
) {
  const role = env("SUPABASE_SERVICE_ROLE_KEY");
  const url = env("SUPABASE_URL");
  const deny = (status: number) => new Response(null, { status });
  const anrop = req.headers.get("authorization") ?? "";
  if (
    !anrop.startsWith("Bearer ") || await sha256(anrop.slice(7)) !== ringnyckel
  ) return deny(403);
  if (
    req.method !== "POST" || new URL(req.url).search ||
    !["", "{}"].includes(await req.text())
  ) return deny(400);
  const owner = env("AGARENS_EPOST");
  const key = env("RESEND_API_KEY");
  if (!role || !owner || /[,;<>\s]/.test(owner) || !key || !url) {
    return deny(503);
  }

  async function rpc(p_typ: string, p_kvitto: string | null = null) {
    const response = await send(url + "/rest/v1/rpc/zeus_agarlarm_476", {
      method: "POST",
      headers: {
        authorization: "Bearer " + role,
        apikey: role!,
        "content-type": "application/json",
      },
      body: JSON.stringify({ p_typ, p_kvitto }),
    });
    if (!response.ok) throw Error();
    return response.json();
  }
  let failed = false;
  for (const typ of ["akut", "om_svarar_inte"]) {
    try {
      const row = await rpc(typ);
      if (!row) continue;
      if (
        !Number.isSafeInteger(row.antal) || row.antal < 1 ||
        !/^[a-f0-9-]{36}$/.test(row.id)
      ) throw Error();
      const subject = typ === "akut"
        ? "Zeus – akut"
        : "Zeus – OM har inte svarat";
      const orsaker = ORSAKER.filter((o) =>
        Array.isArray(row.orsaker) && row.orsaker.includes(o)
      );
      const result = await send("https://api.resend.com/emails", {
        method: "POST",
        headers: {
          authorization: "Bearer " + key,
          "content-type": "application/json",
          "Idempotency-Key": row.id,
        },
        body: JSON.stringify({
          from: owner,
          to: [owner],
          subject,
          text: [subject, row.antal, ...orsaker].join("\n") +
            "\nhttps://project-zeus-sites-admin.vercel.app/v3/#vantar",
        }),
      });
      if (!result.ok) throw Error();
      await rpc(typ, row.id);
    } catch {
      failed = true;
    }
  }
  return deny(failed ? 502 : 204);
}
if (import.meta.main) Deno.serve((req) => agarlarm(req));
