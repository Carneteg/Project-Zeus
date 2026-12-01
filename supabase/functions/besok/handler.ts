import { arRobot, ipFran, MAX_BYTES, tolka } from "./logik.ts";

export const PROVKALLA = "zeus-helhetsprov-v1";
const MARKORFORM = "[a-f0-9]{32}\\.[a-f0-9]{64}";
const PROVMARKOR = new RegExp("^" + MARKORFORM + "$");
const MARKOR_I_TEXT = new RegExp(MARKORFORM);
const PROVORIGIN = /^https:\/\/[a-z0-9][a-z0-9-]*\.vercel\.app$/;
const CORS = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Methods": "POST, OPTIONS",
               "Access-Control-Allow-Headers": "content-type" };
const klart = () => new Response(null, { status: 204, headers: CORS });
type Rpc = (name: string, args: Record<string, unknown>) => Promise<void>;

// Begränsa också bytevolymen före robotfiltret. 091:s tidigare textgräns
// och tolkning gäller fortfarande för varje anrop.
async function lasKropp(req: Request): Promise<string | null> {
  const reader = req.body?.getReader();
  if (!reader) return null;
  try {
    let antal = 0;
    let text = "";
    const decoder = new TextDecoder();
    while (true) {
      const del = await reader.read();
      if (del.done) return text + decoder.decode();
      antal += del.value.byteLength;
      if (antal > MAX_BYTES * 4) {
        await reader.cancel();
        return null;
      }
      text += decoder.decode(del.value, { stream: true });
    }
  } catch {
    return null;
  } finally {
    reader.releaseLock();
  }
}

export function besokHandler(rpc: Rpc) {
  return async (req: Request): Promise<Response> => {
    if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
    if (req.method !== "POST") return new Response(null, { status: 405, headers: CORS });
    const text = await lasKropp(req);
    const b = text && tolka(text);
    if (!b) return klart();
    try {
      const url = new URL(b.url);
      const reserveradMarkor = [...url.searchParams.values(), ...Object.values(b.utm),
                                ...url.pathname.replace(/%2e/gi, ".").split("/")].some(value => MARKOR_I_TEXT.test(value));
      const reserveradKalla = b.utm.source === PROVKALLA || url.searchParams.getAll("utm_source").includes(PROVKALLA);
      if (reserveradKalla || reserveradMarkor) {
        const origin = req.headers.get("origin") ?? "";
        const markor = b.utm.content ?? "";
        if (b.typ === "sidvisning" && !b.klick_id && !b.referrer && !req.headers.has("cookie") &&
            b.utm.source === PROVKALLA && Object.keys(b.utm).length === 2 && PROVMARKOR.test(markor) &&
            PROVORIGIN.test(origin) &&
            b.url === origin + "/?utm_source=" + PROVKALLA + "&utm_content=" + markor) {
          await rpc("zeus_besok_prov_motta_393", {
            p_slug: b.projekt, p_origin: origin, p_url: b.url, p_markor: markor,
          });
        }
        // Det reserverade provspåret går enbart till sin tekniska mottagare.
        return klart();
      }
      const ua = req.headers.get("user-agent");
      if (!arRobot(ua)) {
        await rpc("zeus_besok_registrera", {
          p_slug: b.projekt, p_typ: b.typ, p_url: b.url, p_hanvisare: b.referrer, p_utm: b.utm,
          p_klick_id: b.klick_id, p_ip: ipFran(req.headers), p_webblasare: ua,
        });
      }
    } catch { /* ett besök som inte sparas får aldrig störa sajten */ }
    return klart();
  };
}
