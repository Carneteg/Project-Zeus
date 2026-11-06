import { MODEL, RESERVATION_SEK, costSek, sample, validatedDecision, validatedPrice, validatedUsage } from './trial.ts';

const ORIGINS = ['https://project-zeus-sites-admin.vercel.app', 'https://zeus-kommandobrygga.superisle32.chatgpt.site'];
type Config = { url: string; serviceKey: string; anonKey: string };
class DatabaseError extends Error {
  readonly dailyLimit: boolean;
  constructor(dailyLimit: boolean) { super('database request failed'); this.dailyLimit = dailyLimit; }
}

// 247: sha256 (hex) över provets fasta frågor, som zeus_vaxel_log.beslutsschema_sha256 kräver i typat_beslut.
async function questionsSha256(): Promise<string> {
  const d = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(JSON.stringify(sample.questions)));
  return Array.from(new Uint8Array(d)).map((b) => b.toString(16).padStart(2, '0')).join('');
}

// Dependency injection is used only by offline HTTP tests. Production passes native fetch.
export function createHandler(config: Config, send: typeof fetch = fetch) {
  const cors = (origin: string | null) => ({
    ...(origin && ORIGINS.includes(origin) ? { 'Access-Control-Allow-Origin': origin } : {}),
    'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
    'Access-Control-Allow-Methods': 'POST, OPTIONS', Vary: 'Origin',
  });
  async function db(path: string, method = 'GET', body?: unknown, auth?: string): Promise<unknown> {
    const res = await send(`${config.url}/rest/v1/${path}`, {
      method, headers: { apikey: auth ? config.anonKey : config.serviceKey,
        Authorization: auth ?? `Bearer ${config.serviceKey}`, 'Content-Type': 'application/json',
        ...(method === 'POST' && path === 'zeus_vaxel_log' ? { Prefer: 'return=representation' } : {}) },
      ...(body === undefined ? {} : { body: JSON.stringify(body) }), signal: AbortSignal.timeout(12000),
    });
    if (!res.ok) {
      // Classify the daily guard privately. Never return or log database bodies (may contain secrets).
      const detail = (await res.text()).slice(0, 16000);
      // 247: en andra körning samma dygn efter en klar (eller pågående) körning träffar dagens idempotensnyckel
      // (zeus_vaxel_log_idempotency); det är samma sak som taket: dagens prov är redan använt.
      throw new DatabaseError(detail.includes('jev.prov_per_dygn') || detail.includes('dygnets Jev-tak') ||
        (method === 'POST' && path === 'zeus_vaxel_log' && detail.includes('zeus_vaxel_log_idempotency')));
    }
    const text = await res.text();
    return text ? JSON.parse(text) : null;
  }
  return async (req: Request): Promise<Response> => {
    const origin = req.headers.get('Origin');
    const reply = (status: number, body: unknown) => new Response(JSON.stringify(body), {
      status, headers: { ...cors(origin), 'Content-Type': 'application/json' },
    });
    if (origin && !ORIGINS.includes(origin)) return reply(403, { fel: 'otillåten adress' });
    if (req.method === 'OPTIONS') return new Response('ok', { headers: cors(origin) });
    if (req.method !== 'POST') return reply(405, { fel: 'bara POST' });
    const auth = req.headers.get('Authorization');
    if (!auth) return reply(401, { fel: 'inloggning krävs' });
    try {
      if (await db('rpc/is_admin', 'POST', {}, auth) !== true) return reply(403, { fel: 'bara ägaren' });
    } catch { return reply(403, { fel: 'ägaren kunde inte verifieras' }); }
    let body: unknown;
    try { body = await req.json(); } catch { return reply(400, { fel: 'ogiltigt anrop' }); }
    if (!body || typeof body !== 'object' || Array.isArray(body) || Object.keys(body).length !== 1 ||
        (body as Record<string, unknown>).contract_version !== 1) return reply(400, { fel: 'bara det fasta provbeslutet är tillåtet' });

    let logId: string | null = null;
    let sent = false;
    let charge = 0;
    let knownCharge = false;
    let usage: { input_tokens: number; output_tokens: number } | null = null;
    const started = Date.now();
    try {
      const settings = await db('zeus_installningar?nyckel=eq.nodstopp&select=varde') as { varde: boolean }[];
      if (settings.length !== 1 || settings[0].varde !== false) return reply(503, { fel: 'nödstopp eller okänd driftstatus' });
      const workspace = await db('zeus_workspaces?slug=eq.zeus&select=id,status,vaxel_pa,tillatna_leverantorer') as
        { id: string; status: string; vaxel_pa: boolean; tillatna_leverantorer: string[] }[];
      if (workspace.length !== 1 || workspace[0].status !== 'aktiv' || !workspace[0].vaxel_pa ||
          !workspace[0].tillatna_leverantorer.includes('jev')) return reply(403, { fel: 'Jev är inte tillåten i Zeus' });
      const providers = await db('zeus_providers?id=eq.jev&select=aktiv') as { aktiv: boolean }[];
      if (providers.length !== 1 || providers[0].aktiv !== true) return reply(403, { fel: 'Jev är pausad; ägaren måste aktivera leverantören separat' });
      const prices = await db(`zeus_model_prices_idag?provider=eq.jev&model=eq.${MODEL}&select=aktiv,sek_per_mtok_in,sek_per_mtok_out`) as unknown[];
      const price = prices.length === 1 ? validatedPrice(prices[0]) : null;
      if (!price) return reply(503, { fel: 'Jev-priset är inte verifierat inom provets tak' });
      const logs = await db('zeus_vaxel_log', 'POST', {
        // 247: Jev reserveras bara i klassen typat_beslut, med avtrycket av provets fasta frågor (databasspärren).
        // Jev får aldrig styrkontraktet: raden bär undantaget och ingen stämpel (contracts/zeus/governance.undantag.v1.json).
        workspace_id: workspace[0].id, task_id: null, klass: 'typat_beslut', beslutsschema_sha256: await questionsSha256(),
        styrkontrakt_undantag: 'jev_typat_beslut', provider: 'jev', model: MODEL,
        steg: 1, kritisk: false, topp: false, exekverare: 'owner-jev-trial', prompt_version: 'jev-trial-v1',
        trace_id: crypto.randomUUID(), status: 'reserverad', kostnad_sek: RESERVATION_SEK,
        idempotency_key: `jev-trial-${workspace[0].id}-${new Date().toLocaleDateString('sv-SE', { timeZone: 'Europe/Stockholm' })}`,
      }) as { id: string }[];
      logId = logs[0]?.id ?? null;
      if (!logId) throw new Error('reservation');
      const key = await db('rpc/zeus_edge_read_secret', 'POST', { p_workspace: 'zeus', p_kind: 'jev' });
      if (typeof key !== 'string' || !key.trim()) throw new Error('missing key');
      // Build request before marking sent: invalid headers/credentials cannot create a charge.
      const request = new Request('https://api.typesafe.ai/v1/systemone', {
        method: 'POST', headers: { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' },
        body: JSON.stringify(sample), signal: AbortSignal.timeout(15000),
      });
      sent = true;
      charge = RESERVATION_SEK;
      const res = await send(request);
      if (res.status === 401 || res.status === 403) { charge = 0; knownCharge = true; }
      if (!res.ok) throw new Error('provider refused');
      const payload = await res.json();
      usage = validatedUsage(payload);
      if (usage) { charge = costSek(usage.input_tokens, usage.output_tokens, price); knownCharge = true; }
      const result = validatedDecision(payload);
      if (!result) throw new Error('invalid decision');
      if (charge > RESERVATION_SEK) throw new Error('cost exceeds reservation');
      await db(`zeus_vaxel_log?id=eq.${logId}`, 'PATCH', { status: 'klar', tokens_in: result.input_tokens,
        tokens_out: result.output_tokens, kostnad_sek: charge, latency_ms: Date.now() - started });
      return reply(200, { contract_version: 1, status: 'klar', choice: result.choice, cost_sek: charge,
        model: MODEL, test_case: 'fakturakopia', logged: true });
    } catch (error) {
      if (logId) {
        try { await db(`zeus_vaxel_log?id=eq.${logId}`, 'PATCH', { status: 'fel', kostnad_sek: charge,
          ...(usage ? { tokens_in: usage.input_tokens, tokens_out: usage.output_tokens } : {}),
          latency_ms: Date.now() - started, fel: !sent || knownCharge && charge === 0 ? 'Jev-provet avvisades; kostnad 0 kr' :
            knownCharge ? 'Jev-provet kunde inte slutbekräftas; verifierad kostnad bokförd' : 'Jev-provet saknar bekräftat utfall; reservation 0,01 kr behålls' }); }
        catch { /* Original reservation stays visible if reconciliation itself failed. */ }
      }
      if (error instanceof DatabaseError && error.dailyLimit) return reply(429, { contract_version: 1, status: 'fel', fel: 'Dagens Jev-prov är redan använt' });
      return reply(503, { contract_version: 1, status: 'fel', fel: 'Jev-provet kunde inte bekräftas; kontrollera drift och kostnader' });
    }
  };
}
