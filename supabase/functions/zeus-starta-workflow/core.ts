// zeus-starta-workflow (migration 242): databasen startar workflows i Carneteg/Project-Zeus via GitHub-appen
// "Zeus byggare", med en kortlivad installationstoken, i stället för med Tobias personliga token.
//
// Bara databasen anropar funktionen (pg_net, zeus_starta_workflow). Den skickar ingen nyckel; varje anrop bär en
// engångsbiljett som funktionen löser in med zeus_start_biljett_losa (service_role) innan något görs mot GitHub.
// Biljetten bestämmer workflow, ref och inputs; anropet måste vara exakt detsamma. Därför deployas funktionen med
// verify_jwt = false.
//
// Token och nycklar skrivs aldrig i svar eller loggar. Svaren bär bara koder.

export const REPO_OWNER = "Carneteg";
export const REPO_NAME = "Project-Zeus";
export const REF = "main";

// Exakt de workflows som databasen startar i dag, och vilka inputs var och en tar.
export const WORKFLOWS: Readonly<Record<string, readonly string[]>> = Object.freeze({
  "zeus-cloud-run.yml": ["korning_id"],
  "zeus-project-build.yml": ["korning_id"],
  "zeus-sjalvbygge.yml": ["korning_id"],
  "zeus-agarbeslut.yml": [],
  "zeus-aterstall.yml": [],
});

// Installationstokenens rättigheter: bara starta workflows i det enda repot.
export const RATTIGHETER = Object.freeze({ actions: "write", metadata: "read" });

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const NONCE = /^[0-9a-f]{64}$/;
const APP_ID = /^[1-9][0-9]{0,15}$/;
const MAX_BODY = 4096;
const GITHUB = "https://api.github.com";

export type Start = {
  workflow: string;
  ref: string;
  inputs: Record<string, string>;
  biljett: string;
  nonce: string;
};

export type Beroenden = {
  supabaseUrl: string;
  serviceKey: string;
  appId: string;
  appKey: string;
  fetch: typeof fetch;
  now?: () => number;
  logg?: (rad: Record<string, unknown>) => void;
};

const svar = (status: number, body: Record<string, unknown>) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

function exaktaNycklar(o: Record<string, unknown>, nycklar: readonly string[]): boolean {
  const k = Object.keys(o).sort();
  const v = [...nycklar].sort();
  return k.length === v.length && k.every((x, i) => x === v[i]);
}

function arObjekt(v: unknown): v is Record<string, unknown> {
  return typeof v === "object" && v !== null && !Array.isArray(v);
}

/** Inputs för ett vitlistat workflow, eller null. */
export function provaInputs(workflow: string, inputs: unknown): Record<string, string> | null {
  const tillatna = Object.prototype.hasOwnProperty.call(WORKFLOWS, workflow) ? WORKFLOWS[workflow] : null;
  if (!tillatna || !arObjekt(inputs) || !exaktaNycklar(inputs, tillatna)) return null;
  const ut: Record<string, string> = {};
  for (const k of tillatna) {
    const v = inputs[k];
    if (typeof v !== "string") return null;
    if (k === "korning_id" && !UUID.test(v)) return null;
    ut[k] = v;
  }
  return ut;
}

/** Anropet från databasen, eller null om det inte är exakt rätt form. */
export function tolka(text: string): Start | null {
  if (typeof text !== "string" || text.length === 0 || text.length > MAX_BODY) return null;
  let v: unknown;
  try { v = JSON.parse(text); } catch { return null; }
  if (!arObjekt(v) || !exaktaNycklar(v, ["workflow", "ref", "inputs", "biljett", "nonce"])) return null;
  const { workflow, ref, inputs, biljett, nonce } = v;
  if (typeof workflow !== "string" || ref !== REF) return null;
  if (typeof biljett !== "string" || !UUID.test(biljett) || typeof nonce !== "string" || !NONCE.test(nonce)) return null;
  const prov = provaInputs(workflow, inputs);
  if (!prov) return null;
  return { workflow, ref, inputs: prov, biljett, nonce };
}

/** Samma workflow, ref och inputs som biljetten i databasen. */
export function sammaSomBiljetten(start: Start, biljett: unknown): boolean {
  if (!arObjekt(biljett) || !exaktaNycklar(biljett, ["workflow", "ref", "inputs"])) return false;
  if (biljett.workflow !== start.workflow || biljett.ref !== start.ref) return false;
  const inputs = provaInputs(start.workflow, biljett.inputs);
  return inputs !== null && exaktaNycklar(inputs, Object.keys(start.inputs)) &&
    Object.keys(inputs).every((k) => inputs[k] === start.inputs[k]);
}

// ------------------------------------------------------------------ appens JWT

function b64url(data: Uint8Array | string): string {
  const bytes = typeof data === "string" ? new TextEncoder().encode(data) : data;
  let s = "";
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function derLangd(n: number): number[] {
  if (n < 0x80) return [n];
  const ut: number[] = [];
  while (n > 0) { ut.unshift(n & 0xff); n >>= 8; }
  return [0x80 | ut.length, ...ut];
}

/** En PKCS#1-nyckel (BEGIN RSA PRIVATE KEY, GitHubs format) inslagen som PKCS#8 för WebCrypto. */
export function pkcs1TillPkcs8(pkcs1: Uint8Array): Uint8Array {
  const algoritm = [0x30, 0x0d, 0x06, 0x09, 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x01, 0x05, 0x00];
  const version = [0x02, 0x01, 0x00];
  const okt = [0x04, ...derLangd(pkcs1.length)];
  const inre = version.length + algoritm.length + okt.length + pkcs1.length;
  const ut = new Uint8Array([0x30, ...derLangd(inre), ...version, ...algoritm, ...okt, ...pkcs1]);
  return ut;
}

export class NyckelFel extends Error {}

/** Den privata nyckeln som PKCS#8-byte. Tar PKCS#1 och PKCS#8 i PEM. Felet bär aldrig nyckeln. */
export function lasPem(pem: string): Uint8Array {
  if (typeof pem !== "string" || pem.length > 16384) throw new NyckelFel("key");
  const m = pem.replace(/\\n/g, "\n").match(/-----BEGIN (RSA )?PRIVATE KEY-----([A-Za-z0-9+/=\s]+)-----END (RSA )?PRIVATE KEY-----/);
  if (!m || (m[1] ?? "") !== (m[3] ?? "")) throw new NyckelFel("key");
  let der: Uint8Array;
  try {
    der = Uint8Array.from(atob(m[2].replace(/\s+/g, "")), (c) => c.charCodeAt(0));
  } catch {
    throw new NyckelFel("key");
  }
  if (der.length < 64) throw new NyckelFel("key");
  return m[1] ? pkcs1TillPkcs8(der) : der;
}

export async function appJwt(appId: string, pem: string, nowMs: number): Promise<string> {
  if (!APP_ID.test(appId)) throw new NyckelFel("app_id");
  let nyckel: CryptoKey;
  try {
    nyckel = await crypto.subtle.importKey("pkcs8", new Uint8Array(lasPem(pem)), { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
                                           false, ["sign"]);
  } catch {
    throw new NyckelFel("key");
  }
  const iat = Math.floor(nowMs / 1000) - 60;
  const osignerad = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" })) + "." +
    b64url(JSON.stringify({ iat, exp: iat + 540, iss: appId }));
  const sig = new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", nyckel, new TextEncoder().encode(osignerad)));
  return osignerad + "." + b64url(sig);
}

// ------------------------------------------------------------------ GitHub

function ghHuvud(bearer: string): Record<string, string> {
  return {
    Authorization: "Bearer " + bearer,
    Accept: "application/vnd.github+json",
    "X-GitHub-Api-Version": "2022-11-28",
    "User-Agent": "Zeus-byggare",
    "Content-Type": "application/json",
  };
}

type Steg = "installation" | "access_token";
export class GithubFel extends Error {
  constructor(readonly steg: Steg, readonly status: number) { super(steg); }
}

/** En installationstoken för exakt Carneteg/Project-Zeus med Actions: write och Metadata: read. */
export async function installationstoken(d: Beroenden): Promise<string> {
  const jwt = await appJwt(d.appId, d.appKey, (d.now ?? Date.now)());
  const inst = await d.fetch(`${GITHUB}/repos/${REPO_OWNER}/${REPO_NAME}/installation`, { method: "GET", headers: ghHuvud(jwt) });
  let v: unknown = null;
  try { v = await inst.json(); } catch { /* tomt */ }
  const id = arObjekt(v) ? v.id : null;
  const konto = arObjekt(v) && arObjekt(v.account) ? v.account.login : null;
  if (inst.status !== 200 || typeof id !== "number" || !Number.isInteger(id) || id <= 0 || konto !== REPO_OWNER) {
    throw new GithubFel("installation", inst.status);
  }
  const tok = await d.fetch(`${GITHUB}/app/installations/${id}/access_tokens`, {
    method: "POST", headers: ghHuvud(jwt),
    body: JSON.stringify({ repositories: [REPO_NAME], permissions: { ...RATTIGHETER } }),
  });
  let t: unknown = null;
  try { t = await tok.json(); } catch { /* tomt */ }
  const token = arObjekt(t) ? t.token : null;
  const fick = arObjekt(t) && arObjekt(t.permissions) ? t.permissions : null;
  if (tok.status !== 201 || typeof token !== "string" || token.length < 20 || token.length > 512) {
    throw new GithubFel("access_token", tok.status);
  }
  if (!fick || fick.actions !== "write") {
    // GitHub gav en token utan Actions: write. Den återkallas innan felet kastas.
    await aterkalla(d, token);
    throw new GithubFel("access_token", tok.status);
  }
  return token;
}

/** Återkallar en installationstoken (bästa försök; utfallet påverkar inte svaret). */
export async function aterkalla(d: Beroenden, token: string): Promise<void> {
  try {
    const del = await d.fetch(`${GITHUB}/installation/token`, { method: "DELETE", headers: ghHuvud(token) });
    await del.body?.cancel();
  } catch { /* bästa försök */ }
}

async function losBiljett(d: Beroenden, start: Start): Promise<unknown> {
  const res = await d.fetch(`${d.supabaseUrl}/rest/v1/rpc/zeus_start_biljett_losa`, {
    method: "POST",
    headers: { apikey: d.serviceKey, Authorization: `Bearer ${d.serviceKey}`, "Content-Type": "application/json" },
    body: JSON.stringify({ p_biljett: start.biljett, p_nonce: start.nonce }),
  });
  if (!res.ok) return null;
  try { return await res.json(); } catch { return null; }
}

// ------------------------------------------------------------------ anropet

export function skapaHanterare(d: Beroenden): (req: Request) => Promise<Response> {
  const logg = d.logg ?? ((rad) => console.log(JSON.stringify(rad)));
  return async (req: Request) => {
    if (req.method !== "POST") return svar(405, { fel: "bara_post" });
    let text = "";
    try { text = await req.text(); } catch { /* tomt */ }
    const start = tolka(text);
    if (!start) {
      logg({ utfall: "ogiltigt_anrop" });
      return svar(400, { fel: "ogiltigt_anrop" });
    }
    const bas = { workflow: start.workflow, biljett: start.biljett };
    let biljett: unknown;
    try {
      biljett = await losBiljett(d, start);
    } catch {
      logg({ ...bas, utfall: "databasen_svarar_inte" });
      return svar(503, { fel: "databasen_svarar_inte" });
    }
    if (!sammaSomBiljetten(start, biljett)) {
      logg({ ...bas, utfall: "obehorig" });
      return svar(403, { fel: "obehorig" });
    }
    let token: string;
    try {
      token = await installationstoken(d);
    } catch (e) {
      const steg = e instanceof GithubFel ? e.steg : e instanceof NyckelFel ? "nyckel" : "natverk";
      const status = e instanceof GithubFel ? e.status : 0;
      logg({ ...bas, utfall: "app_token", steg, status });
      return svar(502, { fel: "app_token", steg, status });
    }
    let status = 0;
    try {
      const res = await d.fetch(
        `${GITHUB}/repos/${REPO_OWNER}/${REPO_NAME}/actions/workflows/${encodeURIComponent(start.workflow)}/dispatches`,
        { method: "POST", headers: ghHuvud(token), body: JSON.stringify({ ref: REF, inputs: start.inputs }) },
      );
      status = res.status;
      await res.body?.cancel();
    } catch {
      status = 0;
    }
    // Tokenen behövs inte mer; den återkallas (bästa försök, utfallet påverkar inte svaret).
    await aterkalla(d, token);
    if (status === 204) {
      logg({ ...bas, utfall: "startad", status });
      return new Response(null, { status: 204 });
    }
    logg({ ...bas, utfall: "github", status });
    return svar(502, { fel: "github", status });
  };
}
