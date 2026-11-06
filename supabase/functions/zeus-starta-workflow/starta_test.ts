import { assert, assertEquals, assertRejects } from "jsr:@std/assert@1.0.13";
import {
  appJwt, lasPem, NyckelFel, pkcs1TillPkcs8, provaInputs, RATTIGHETER, sammaSomBiljetten, skapaHanterare, tolka,
  WORKFLOWS,
} from "./core.ts";

const KORNING = "0b4d9a2e-1c3f-4e5a-9b7c-8d6e5f4a3b2c";
const BILJETT = "6f1e2d3c-4b5a-4968-8776-655443322110";
const NONCE = "ab".repeat(32);
const TOKEN = "ghs_" + "x".repeat(36);

function pem(der: Uint8Array, typ: string): string {
  let s = "";
  for (const b of der) s += String.fromCharCode(b);
  const b64 = btoa(s).match(/.{1,64}/g)!.join("\n");
  return `-----BEGIN ${typ}-----\n${b64}\n-----END ${typ}-----\n`;
}

// PKCS#1 ur PKCS#8: den sista OCTET STRING i strukturen.
function pkcs8TillPkcs1(der: Uint8Array): Uint8Array {
  let i = 0;
  const las = () => {
    const tag = der[i++];
    let n = der[i++];
    if (n & 0x80) { const k = n & 0x7f; n = 0; for (let j = 0; j < k; j++) n = (n << 8) | der[i++]; }
    return { tag, n };
  };
  las();                       // SEQUENCE
  const version = las().n;     // INTEGER 0 (i += las().n läser i före anropet)
  i += version;
  const algoritm = las().n;    // AlgorithmIdentifier
  i += algoritm;
  const okt = las();           // OCTET STRING
  return der.slice(i, i + okt.n);
}

const nycklar = await crypto.subtle.generateKey(
  { name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: "SHA-256" },
  true, ["sign", "verify"]);
const PKCS8 = new Uint8Array(await crypto.subtle.exportKey("pkcs8", nycklar.privateKey));
const PEM8 = pem(PKCS8, "PRIVATE KEY");
const PEM1 = pem(pkcs8TillPkcs1(PKCS8), "RSA PRIVATE KEY");

function anrop(over: Record<string, unknown> = {}): Record<string, unknown> {
  return { workflow: "zeus-cloud-run.yml", ref: "main", inputs: { korning_id: KORNING }, biljett: BILJETT, nonce: NONCE, ...over };
}

type Kall = { url: string; method: string; headers: Record<string, string>; body: string | null };

function falskNat(opts: {
  biljett?: unknown; biljettStatus?: number; inst?: number; konto?: string; tok?: number; perms?: unknown; dispatch?: number;
} = {}) {
  const kall: Kall[] = [];
  const f = (input: string | URL | Request, init?: RequestInit): Promise<Response> => {
    const url = String(input);
    const headers = (init?.headers ?? {}) as Record<string, string>;
    kall.push({ url, method: init?.method ?? "GET", headers, body: (init?.body as string) ?? null });
    const js = (status: number, v: unknown) => new Response(JSON.stringify(v), { status });
    if (url.endsWith("/rest/v1/rpc/zeus_start_biljett_losa")) {
      return Promise.resolve(js(opts.biljettStatus ?? 200, "biljett" in opts ? opts.biljett
        : { workflow: "zeus-cloud-run.yml", ref: "main", inputs: { korning_id: KORNING } }));
    }
    if (url === "https://api.github.com/repos/Carneteg/Project-Zeus/installation") {
      return Promise.resolve(js(opts.inst ?? 200, { id: 4242, account: { login: opts.konto ?? "Carneteg" } }));
    }
    if (url === "https://api.github.com/app/installations/4242/access_tokens") {
      return Promise.resolve(js(opts.tok ?? 201, { token: TOKEN, permissions: "perms" in opts ? opts.perms : { actions: "write", metadata: "read" } }));
    }
    if (url.includes("/dispatches")) return Promise.resolve(new Response(null, { status: opts.dispatch ?? 204 }));
    if (url === "https://api.github.com/installation/token") return Promise.resolve(new Response(null, { status: 204 }));
    return Promise.resolve(new Response("okänd", { status: 599 }));
  };
  return { kall, fetch: f as typeof fetch };
}

function hanterare(nat: ReturnType<typeof falskNat>, logg: Record<string, unknown>[] = [], appKey = PEM1) {
  return skapaHanterare({ supabaseUrl: "https://db.example", serviceKey: "service-nyckel-hemlig", appId: "123456",
                          appKey, fetch: nat.fetch, now: () => 1_800_000_000_000, logg: (r) => logg.push(r) });
}

const post = (body: unknown) =>
  new Request("https://fn.example/", { method: "POST", body: typeof body === "string" ? body : JSON.stringify(body) });

Deno.test("vitlistan är exakt de fem workflows som databasen startar", () => {
  assertEquals(Object.keys(WORKFLOWS).sort(), ["zeus-agarbeslut.yml", "zeus-aterstall.yml", "zeus-cloud-run.yml",
                                               "zeus-project-build.yml", "zeus-sjalvbygge.yml"]);
  assertEquals(RATTIGHETER, { actions: "write", metadata: "read" });
  assertEquals(provaInputs("zeus-agarbeslut.yml", {}), {});
  assertEquals(provaInputs("zeus-agarbeslut.yml", { x: "1" }), null);
  assertEquals(provaInputs("zeus-sjalvbygge.yml", { korning_id: KORNING }), { korning_id: KORNING });
  assertEquals(provaInputs("zeus-sjalvbygge.yml", { korning_id: "inte" }), null);
  assertEquals(provaInputs("zeus-build-live.yml", {}), null);
  assertEquals(provaInputs("toString", {}), null);
  assertEquals(provaInputs("__proto__", {}), null);
});

Deno.test("tolka: bara exakt rätt form", () => {
  assertEquals(tolka(JSON.stringify(anrop()))?.inputs, { korning_id: KORNING });
  for (const fel of [
    anrop({ ref: "dev" }), anrop({ ref: "refs/heads/main" }), anrop({ workflow: "zeus-build-live.yml" }),
    anrop({ workflow: "../zeus-cloud-run.yml" }), anrop({ inputs: {} }), anrop({ inputs: { korning_id: KORNING, x: "1" } }),
    anrop({ inputs: { korning_id: 5 } }), anrop({ biljett: "x" }), anrop({ nonce: "AB".repeat(32) }),
    anrop({ nonce: "ab" }), anrop({ extra: 1 }), anrop({ workflow: "zeus-agarbeslut.yml" }),
  ]) {
    assertEquals(tolka(JSON.stringify(fel)), null, JSON.stringify(fel));
  }
  for (const fel of ["", "inte json", "[1]", "null", "x".repeat(5000)]) assertEquals(tolka(fel), null);
});

Deno.test("biljetten måste vara exakt densamma som anropet", () => {
  const s = tolka(JSON.stringify(anrop()))!;
  assert(sammaSomBiljetten(s, { workflow: "zeus-cloud-run.yml", ref: "main", inputs: { korning_id: KORNING } }));
  assert(!sammaSomBiljetten(s, null));
  assert(!sammaSomBiljetten(s, { workflow: "zeus-project-build.yml", ref: "main", inputs: { korning_id: KORNING } }));
  assert(!sammaSomBiljetten(s, { workflow: "zeus-cloud-run.yml", ref: "main", inputs: { korning_id: BILJETT } }));
  assert(!sammaSomBiljetten(s, { workflow: "zeus-cloud-run.yml", ref: "main", inputs: {} }));
  assert(!sammaSomBiljetten(s, { workflow: "zeus-cloud-run.yml", ref: "main", inputs: { korning_id: KORNING }, x: 1 }));
});

Deno.test("appens JWT: PKCS#1 och PKCS#8, RS256, signaturen går att verifiera", async () => {
  assertEquals(lasPem(PEM8), PKCS8);
  assertEquals(lasPem(PEM1), pkcs1TillPkcs8(pkcs8TillPkcs1(PKCS8)));
  assertEquals(lasPem(PEM1.replace(/\n/g, "\\n")), lasPem(PEM1));
  for (const key of [PEM1, PEM8]) {
    const jwt = await appJwt("123456", key, 1_800_000_000_000);
    const [h, p, s] = jwt.split(".");
    const dek = (x: string) => JSON.parse(atob(x.replace(/-/g, "+").replace(/_/g, "/")));
    assertEquals(dek(h), { alg: "RS256", typ: "JWT" });
    assertEquals(dek(p), { iat: 1_799_999_940, exp: 1_800_000_480, iss: "123456" });
    const sig = Uint8Array.from(atob(s.replace(/-/g, "+").replace(/_/g, "/")), (c) => c.charCodeAt(0));
    assert(await crypto.subtle.verify("RSASSA-PKCS1-v1_5", nycklar.publicKey, sig, new TextEncoder().encode(h + "." + p)));
  }
  await assertRejects(() => appJwt("0", PEM1, 0), NyckelFel);
  await assertRejects(() => appJwt("12a", PEM1, 0), NyckelFel);
  await assertRejects(() => appJwt("123", "inte en nyckel", 0), NyckelFel);
  await assertRejects(() => appJwt("123", "-----BEGIN RSA PRIVATE KEY-----\nAAAA\n-----END PRIVATE KEY-----", 0), NyckelFel);
});

Deno.test("en giltig start: biljetten först, sedan appens token, dispatch till main och token återkallas", async () => {
  const nat = falskNat();
  const logg: Record<string, unknown>[] = [];
  const res = await hanterare(nat, logg)(post(anrop()));
  assertEquals(res.status, 204);
  assertEquals(await res.text(), "");
  assertEquals(nat.kall.map((k) => `${k.method} ${k.url}`), [
    "POST https://db.example/rest/v1/rpc/zeus_start_biljett_losa",
    "GET https://api.github.com/repos/Carneteg/Project-Zeus/installation",
    "POST https://api.github.com/app/installations/4242/access_tokens",
    "POST https://api.github.com/repos/Carneteg/Project-Zeus/actions/workflows/zeus-cloud-run.yml/dispatches",
    "DELETE https://api.github.com/installation/token",
  ]);
  assertEquals(JSON.parse(nat.kall[0].body!), { p_biljett: BILJETT, p_nonce: NONCE });
  assertEquals(JSON.parse(nat.kall[2].body!), { repositories: ["Project-Zeus"], permissions: { actions: "write", metadata: "read" } });
  assertEquals(JSON.parse(nat.kall[3].body!), { ref: "main", inputs: { korning_id: KORNING } });
  assertEquals(nat.kall[3].headers.Authorization, "Bearer " + TOKEN);
  assert(nat.kall[1].headers.Authorization.startsWith("Bearer ey"));
  assertEquals(logg, [{ workflow: "zeus-cloud-run.yml", biljett: BILJETT, utfall: "startad", status: 204 }]);
});

Deno.test("utan giltig biljett görs inget mot GitHub", async () => {
  for (const opts of [{ biljett: null }, { biljettStatus: 401 },
                      { biljett: { workflow: "zeus-sjalvbygge.yml", ref: "main", inputs: { korning_id: KORNING } } },
                      { biljett: { workflow: "zeus-cloud-run.yml", ref: "main", inputs: { korning_id: BILJETT } } }]) {
    const nat = falskNat(opts);
    const res = await hanterare(nat)(post(anrop()));
    assertEquals(res.status, 403, JSON.stringify(opts));
    assertEquals(nat.kall.filter((k) => k.url.includes("github")).length, 0);
  }
});

Deno.test("fel form, fel metod: inget anrop alls", async () => {
  for (const [req, status] of [
    [new Request("https://fn.example/", { method: "GET" }), 405],
    [new Request("https://fn.example/", { method: "OPTIONS" }), 405],
    [post(anrop({ ref: "dev" })), 400],
    [post(anrop({ workflow: "zeus-build-live.yml" })), 400],
    [post("inte json"), 400],
  ] as [Request, number][]) {
    const nat = falskNat();
    assertEquals((await hanterare(nat)(req)).status, status);
    assertEquals(nat.kall.length, 0);
  }
});

Deno.test("appen saknar installation eller Actions: write: 502 med steget, ingen dispatch", async () => {
  for (const [opts, steg, status] of [
    [{ inst: 404 }, "installation", 404], [{ konto: "Annan" }, "installation", 200],
    [{ tok: 422 }, "access_token", 422], [{ perms: { metadata: "read" } }, "access_token", 201],
  ] as [Record<string, unknown>, string, number][]) {
    const nat = falskNat(opts);
    const res = await hanterare(nat)(post(anrop()));
    assertEquals(res.status, 502);
    assertEquals(await res.json(), { fel: "app_token", steg, status });
    assertEquals(nat.kall.filter((k) => k.url.includes("/dispatches")).length, 0);
  }
  const nat = falskNat();
  const res = await hanterare(nat, [], "inte en nyckel")(post(anrop()));
  assertEquals(await res.json(), { fel: "app_token", steg: "nyckel", status: 0 });
});

Deno.test("en token utan Actions: write återkallas innan felet, och ingen dispatch görs", async () => {
  const nat = falskNat({ perms: { metadata: "read" } });
  const res = await hanterare(nat)(post(anrop()));
  assertEquals(res.status, 502);
  assertEquals(await res.json(), { fel: "app_token", steg: "access_token", status: 201 });
  const del = nat.kall.filter((k) => k.method === "DELETE");
  assertEquals(del.map((k) => k.url), ["https://api.github.com/installation/token"]);
  assertEquals(del[0].headers.Authorization, "Bearer " + TOKEN);
  assertEquals(nat.kall.filter((k) => k.url.includes("/dispatches")).length, 0);
  assert(nat.kall.indexOf(del[0]) > nat.kall.findIndex((k) => k.url.endsWith("/access_tokens")));
});

Deno.test("GitHub avvisar starten: 502 med GitHubs status", async () => {
  const nat = falskNat({ dispatch: 403 });
  const res = await hanterare(nat)(post(anrop()));
  assertEquals(res.status, 502);
  assertEquals(await res.json(), { fel: "github", status: 403 });
  assert(nat.kall.some((k) => k.method === "DELETE"));
});

Deno.test("aldrig token, nyckel eller kod i svar eller logg", async () => {
  for (const opts of [{}, { dispatch: 422 }, { tok: 422 }, { biljett: null }]) {
    const nat = falskNat(opts);
    const logg: Record<string, unknown>[] = [];
    const res = await hanterare(nat, logg)(post(anrop()));
    const ut = (await res.text()) + JSON.stringify(logg);
    for (const hemligt of [TOKEN, NONCE, "service-nyckel-hemlig", "BEGIN", "Bearer"]) {
      assert(!ut.includes(hemligt), `${hemligt} läckte: ${ut}`);
    }
  }
});

Deno.test("index.ts läser bara sina fyra miljövariabler", async () => {
  const src = await Deno.readTextFile(new URL("./index.ts", import.meta.url));
  assertEquals([...src.matchAll(/Deno\.env\.get\("([A-Z_]+)"\)/g)].map((m) => m[1]).sort(),
               ["SUPABASE_SERVICE_ROLE_KEY", "SUPABASE_URL", "ZEUS_BYGGARE_APP_ID", "ZEUS_BYGGARE_APP_KEY"]);
});
