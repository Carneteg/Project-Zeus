// Stripe (083): produkt, pris i SEK och betallänk för ett projekt med
// mandatet salja, och webhooken första gången. Anropas av exekveraren
// (service_role). Webhookens hemlighet går direkt till Vault via databasen.
// Deploykrav: verify_jwt=false (--no-verify-jwt), eftersom molnets sb_secret
// inte är en JWT. Behörigheten prövas i funktionen (_shared/exekverare.ts).
import { type Bindning, kontoHint, kortKonto, matchar, miljoForNyckel, TESTLAGE_KATEGORI, testlageBeslut } from "./aktiveringssparr.ts";
import { arExekveraren } from "../_shared/exekverare.ts";
import { HANDELSER_TEXT, handelserForm, intervallOk, lankForm, prisForm, prisOk, produktForm, STRIPE_BAS, webhookForm } from "../_shared/stripe.ts";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const SECRET_KEYS = Deno.env.get("SUPABASE_SECRET_KEYS") ?? null;

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

async function rpc(name: string, args: Record<string, unknown>): Promise<unknown> {
  const res = await fetch(`${SUPABASE_URL}/rest/v1/rpc/${name}`, {
    method: "POST", headers: { apikey: SERVICE_KEY, Authorization: `Bearer ${SERVICE_KEY}`, "Content-Type": "application/json" },
    body: JSON.stringify(args),
  });
  const text = await res.text();
  if (!res.ok) throw new Error(text.slice(0, 300));
  return text ? JSON.parse(text) : null;
}

async function rad(path: string): Promise<Record<string, unknown> | null> {
  const res = await fetch(`${SUPABASE_URL}/rest/v1/${path}`, {
    headers: { apikey: SERVICE_KEY, Authorization: `Bearer ${SERVICE_KEY}`, Accept: "application/json" },
  });
  const text = await res.text();
  if (!res.ok) throw new Error(text.slice(0, 300));
  const rows = text ? JSON.parse(text) : [];
  return Array.isArray(rows) && rows.length ? rows[0] as Record<string, unknown> : null;
}

/** Ägarens senast besvarade kort om testläge i projektet. Ett senare Nej stänger;
 *  bara ägarens eget Ja, bundet till ett aktivt sandlådekonto, öppnar. */
async function testlage(projekt: string): Promise<Bindning | null> {
  if (!/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/.test(String(projekt))) return null;
  const kort = await rad(`zeus_agarbeslut?select=project_id,status,svar,svar_av,detaljer&kategori=eq.${TESTLAGE_KATEGORI}` +
    `&project_id=eq.${projekt}&svar=not.is.null&order=besvarad_at.desc.nullslast&limit=1`);
  const id = kortKonto(kort);
  if (!id) return null;
  const konto = await rad(`board_stripe_accounts?select=account_id,mode,active,sales_paused&account_id=eq.${id}&limit=1`);
  return testlageBeslut(projekt, kort, konto);
}

async function stripe(key: string, path: string, body: string): Promise<Record<string, unknown>> {
  const res = await fetch(`${STRIPE_BAS}${path}`, {
    method: "POST", headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/x-www-form-urlencoded" }, body,
    signal: AbortSignal.timeout(20_000),
  });
  const data = await res.json().catch(() => ({})) as Record<string, unknown>;
  if (!res.ok) throw new Error(`Stripe ${res.status}`);
  return data;
}

async function stripeKonto(key: string): Promise<string | null> {
  const res = await fetch(`${STRIPE_BAS}/account`, {
    headers: { Authorization: `Bearer ${key}` }, signal: AbortSignal.timeout(20_000),
  });
  const data = await res.json().catch(() => ({})) as Record<string, unknown>;
  if (!res.ok) throw new Error(`Stripe ${res.status}`);
  return typeof data.id === "string" ? data.id : null;
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json(405, { fel: "bara POST" });
  if (!arExekveraren(req.headers.get("Authorization"), req.headers.get("apikey"), SECRET_KEYS, SERVICE_KEY)) return json(401, { fel: "bara exekveraren skapar betallänkar" });
  let b: { task_id?: string; namn?: string; pris_sek?: number; beskrivning?: string; intervall?: unknown };
  try { b = await req.json(); } catch { return json(400, { fel: "inte JSON" }); }
  const pris = Number(b.pris_sek);
  if (!prisOk(pris)) return json(400, { fel: "priset ska vara 5–50 000 kr" });
  if (String(b.namn ?? "").trim().length < 3) return json(400, { fel: "namnet ska vara minst 3 tecken" });
  // 453: utan intervall är det ett engångsköp som förut; manad ger ett månadsabonnemang.
  const intervall = b.intervall ?? "engang";
  if (!intervallOk(intervall)) return json(400, { fel: "intervall ska vara engang eller manad" });
  try {
    const l = await rpc("zeus_stripe_lage_for", { p_task: b.task_id }) as
      { projekt_id: string; webhook: string | null; webhook_handelser: string | null };
    // 089 ger inget aktiveringsbeslut. Det enda som öppnar vägen är ägarens Ja
    // på kortet för testläge (aktiveringssparr.ts), bundet till projekt, konto
    // och sandlåda. Ingen uppgift från klienten räknas. Utan beslut nekas allt
    // innan nyckeln läses.
    const beslut = await testlage(l?.projekt_id);
    if (!beslut) {
      return json(403, { fel: "Betalningsaktivering saknar ägarens beslut om testläge för projektet och kontot." });
    }
    let key: string;
    try { key = await rpc("zeus_edge_read_secret", { p_workspace: "zeus", p_kind: "stripe" }) as string; }
    catch { return json(409, { fel: "ingen aktiv Stripe-nyckel på nyckelsidan" }); }
    // Skarpt läge är stängt: en nyckel som inte är en testnyckel når aldrig Stripe.
    const miljo = miljoForNyckel(key);
    if (miljo !== "sandbox") return json(403, { fel: "Bara testläge är öppet; den aktiva Stripe-nyckeln är inte en testnyckel." });
    const konto = await stripeKonto(key);
    const verifieradVag: Bindning | null = konto ? { projekt_id: l.projekt_id, konto_id: konto, miljo } : null;
    if (!matchar(l.projekt_id, beslut, verifieradVag)) {
      return json(403, { fel: `Testnyckeln hör till ett annat Stripe-konto (…${kontoHint(konto)}) än beslutet (…${kontoHint(beslut.konto_id)}).` });
    }
    if (!l.webhook) {
      const w = await stripe(key, "/webhook_endpoints", webhookForm(`${SUPABASE_URL}/functions/v1/stripe-webhook`));
      await rpc("zeus_stripe_webhook_registrera", { p_endpoint: w.id, p_hemlighet: w.secret });
      await rpc("zeus_stripe_webhook_handelser", { p_handelser: HANDELSER_TEXT });
    } else if (l.webhook_handelser !== HANDELSER_TEXT && /^we_[A-Za-z0-9]+$/.test(l.webhook)) {
      // 089: listan har ändrats sedan webhooken skapades.
      await stripe(key, `/webhook_endpoints/${l.webhook}`, handelserForm());
      await rpc("zeus_stripe_webhook_handelser", { p_handelser: HANDELSER_TEXT });
    }
    const produkt = await stripe(key, "/products", produktForm(String(b.namn ?? ""), String(b.beskrivning ?? ""), l.projekt_id));
    const price = await stripe(key, "/prices", prisForm(String(produkt.id), pris, intervall));
    const lank = await stripe(key, "/payment_links", lankForm(String(price.id), l.projekt_id));
    await rpc("zeus_projekt_erbjudande_spara", {
      p_task: b.task_id, p_namn: b.namn, p_pris_sek: pris, p_produkt: produkt.id, p_pris: price.id,
      p_lank_id: lank.id, p_lank: lank.url,
    });
    return json(200, { betallank: lank.url });
  } catch (e) {
    const m = String((e as Error).message);
    return json(m.includes("zeus_spärr") ? 403 : 500,
      { fel: m.includes("zeus_spärr") || m.startsWith("Stripe") ? m.slice(0, 200) : "betallänken skapades inte" });
  }
});
