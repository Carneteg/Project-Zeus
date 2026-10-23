// Kain-gateway (149): stabil Edge Function som hosted-agenten Kain anropar
// UTGÅENDE över HTTPS. Kain exponeras aldrig publikt; den här funktionen är
// den enda dörren in till Kains uppdragskö.
//
//   * verify_jwt=false (config.toml): JWT är avstängt, den här funktionen
//     gör sin egen constant-time-verifiering av en separat bearer-token
//     vars SHA-256 ligger i kain_tokens (migration 149)
//   * machine-to-machine: inga CORS-headers, OPTIONS nekas, frågesträng
//     nekas (token i URL är förbjudet), bara POST
//   * alla ändringar går genom service-RPC:erna i migration 149 (claim med
//     SKIP LOCKED/leasing, heartbeat, terminal complete/fail, frigör med
//     backoff, framsteg); funktionen använder service_role men RPC:erna är
//     revokerade från anon/authenticated/public
//   * inga secrets i svar eller loggar; oväntade fel blir 'internt_fel'
//
// Driftsättning: supabase functions deploy kain-gateway --no-verify-jwt
// (verify_jwt=false). Ägaren provisionerar token först, se
// docs/cloud/KAIN-GATEWAY.md.
import {
  type Action, type KainRequest, bearerToken, felSvar, json, lyckat, oversattFel,
  redactSecrets, rpcFor, validateRequest, verifieraToken,
} from "./core.ts";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const TIMEOUT_MS = 15_000;

class DbFel extends Error {}

async function rpc<T>(namn: string, params: Record<string, unknown>): Promise<T> {
  const styrdaSignal = AbortSignal.timeout(TIMEOUT_MS);
  const res = await fetch(`${SUPABASE_URL}/rest/v1/rpc/${namn}`, {
    method: "POST",
    signal: styrdaSignal,
    headers: {
      apikey: SERVICE_KEY,
      Authorization: `Bearer ${SERVICE_KEY}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify(params),
  });
  const text = await res.text();
  if (!res.ok) {
    let meddelande = `rpc ${namn} misslyckades`;
    try {
      meddelande = (JSON.parse(text).message as string) ?? meddelande;
    } catch { /* rå text används inte */ }
    throw new DbFel(meddelande);
  }
  return (text ? JSON.parse(text) : null) as T;
}

// Uppslag av tokenhash i kontrollplanen (unikt index på SHA-256).
// Jämförelsen sker dessutom i konstant tid i verifieraToken; detta är
// bara hämtningen av kandidatraden.
async function hamtaToken(hash: string): Promise<{ id: string; token_sha256: string } | null> {
  const rader = await rpc<{ id: string; token_sha256: string }[]>("kain_token_uppslag", { p_sha256: hash });
  return rader[0] ?? null;
}

Deno.serve(async (req: Request) => {
  // Machine-to-machine: ingen CORS, inga OPTIONS, bara POST, aldrig query.
  if (req.method === "OPTIONS") return json(405, { fel: { kod: "ogiltigt_anrop", meddelande: "bara POST" } });
  if (req.method !== "POST") return json(405, { fel: { kod: "ogiltigt_anrop", meddelande: "bara POST" } });
  const url = new URL(req.url);
  if (url.search !== "") {
    return felSvar(400, "ogiltigt_anrop", "frågesträng är förbjuden; token hör hemma i headern");
  }

  const presenterad = bearerToken(req.headers.get("Authorization"));
  if (!presenterad) {
    return felSvar(401, "obehorig", "saknar giltig Authorization: Bearer");
  }
  let token: { id: string } | null;
  try {
    token = await verifieraToken(presenterad, hamtaToken);
  } catch (err) {
    // Databasfel vid uppslag: generiskt fel, aldrig råtext, aldrig token.
    console.error("kain-gateway: tokenuppslag misslyckades");
    return felSvar(500, "internt_fel", "internt fel");
  }
  if (!token) {
    // Aldrig logga den presenterade token; aldrig säga varför.
    console.warn("kain-gateway: obehorig anrop");
    return felSvar(401, "obehorig", "obehorig");
  }

  let body: unknown;
  try {
    body = await req.json();
  } catch {
    return felSvar(400, "ogiltigt_anrop", "anropet är inte JSON");
  }
  const problem = validateRequest(body);
  if (problem.length > 0) {
    return felSvar(400, "ogiltigt_anrop", redactSecrets(problem.join("; ")));
  }
  const anrop = body as KainRequest;

  const { rpc: namn, params } = rpcFor(anrop.action as Action, anrop, token.id);
  try {
    const resultat = await rpc<unknown>(namn, params);
    // claim returnerar en rad eller tom mängd: normalisera till {job}.
    if (anrop.action === "claim") {
      const rader = (resultat as unknown[]) ?? [];
      return lyckat({ job: rader[0] ?? null });
    }
    return lyckat(resultat ?? {});
  } catch (err) {
    const fel = oversattFel(err);
    const status = fel.kod === "sparr" ? 409 : fel.kod === "for_stort" ? 413 : 500;
    return felSvar(status, fel.kod, fel.meddelande);
  }
});
