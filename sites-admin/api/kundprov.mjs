// Vercels Node-funktion. Bara uppgifter som får lämnas efter samma ägarkontroll som i v3.
const SUPABASE_URL = "https://zxxxmxrhvhxpvgqebqhb.supabase.co";
const PUBLIC_KEY = "sb_publishable_N0Whk7UaDZUhO21G96k8yg_PADS2-SX";
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const arkiv = {
  "34892b56-244f-4bb0-b2f0-b39827af8644": {
    slug: "elpriskollen",
    provtid: "2026-12-01T18:09:32.817274+00:00",
    sammanfattning: "Historiskt prov med fem skriptade profiler och sju uppgifter. Morgondagens 404-svar för valt område saknas i underlaget.",
    omfattning: "Priser i valt elområde, billigaste tretimmarsperioden, återbesök och besked om morgondagens priser. Provet använde fasta prisdata.",
    krav: "K1, K2, K3 och K5",
    rapport: "https://github.com/Carneteg/Project-Zeus/blob/78247a4b087483255f3080ab3f3a760676052199/docs/prov/kundpanel/elpriskollen-46711184138/README.md",
    provfall: "https://github.com/Carneteg/Project-Zeus/blob/0e4054b68eae6fba15ad22709dae61a7b688d9f5/cloud/elpriskollen_panel_cases.json",
    fynd: {
      tid: "2026-12-01T18:48:49Z",
      rubrik: "Fel pris efter snabbt byte av elområde",
      observation: "SE4 var valt när ett sent svar från SE2 skrev över priserna för båda dygnen.",
      atgard: "Rättningen klarade tre webbläsarprov. Nästa steg är att föra in den i produktens repo och prova den publicerade versionen.",
      kalla: "https://github.com/Carneteg/Project-Zeus/pull/1253#issuecomment-7321650772"
    }
  }
};

export default async function kundprov(req, res) {
  res.setHeader("Cache-Control", "private, no-store");
  res.setHeader("Vary", "Authorization");
  if (req.method !== "GET") {
    res.setHeader("Allow", "GET");
    return res.status(405).end();
  }
  const id = new URL(req.url, "http://localhost").searchParams.get("projekt");
  if (!UUID.test(id || "")) return res.status(400).end();
  const authorization = req.headers.authorization;
  if (typeof authorization !== "string" || !/^Bearer [^\s,]+$/i.test(authorization)) return res.status(401).end();
  const options = {
    headers: {apikey: PUBLIC_KEY, Authorization: authorization},
    redirect: "error", signal: AbortSignal.timeout(4000), cache: "no-store"
  };
  try {
    const admin = await fetch(SUPABASE_URL + "/rest/v1/rpc/is_admin", options);
    if (admin.status === 401 || admin.status === 403) return res.status(admin.status).end();
    if (!admin.ok) return res.status(503).end();
    if (await admin.json() !== true) return res.status(403).end();
    const project = await fetch(SUPABASE_URL + "/rest/v1/board_projects?select=id,slug&id=eq." + id + "&limit=1", options);
    if (!project.ok) return res.status(503).end();
    const rows = await project.json();
    if (!Array.isArray(rows)) return res.status(503).end();
    if (rows.length !== 1 || rows[0]?.id !== id) return res.status(404).end();
    const prov = arkiv[id];
    return res.status(200).json({projekt_id: id, prov: prov && rows[0].slug === prov.slug ? prov : null});
  } catch {
    return res.status(503).end();
  }
}
