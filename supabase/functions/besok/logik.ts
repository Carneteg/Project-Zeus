// Besöksräknarens rena logik (091): tolka sajtens anrop och sortera bort
// robotar. Inget nätverk här. Mönstret kommer från Umami (MIT); ingen kod kopierad.

export const MAX_BYTES = 4096;
const ROBOT = /bot|crawl|spider|slurp|preview|headless|lighthouse|pingdom|uptime|monitor|curl|wget|python-requests|httpclient|go-http|java\//i;
const SLUG = /^[a-z0-9]([a-z0-9-]{1,28}[a-z0-9])$/;
const KLICK = /^[A-Za-z0-9_-]{8,64}$/;

export type Besok = {
  projekt: string; typ: "sidvisning" | "kopklick"; url: string; referrer: string | null;
  utm: Record<string, string>; klick_id: string | null;
};

export function arRobot(webblasare: string | null): boolean {
  return !webblasare || webblasare.length < 10 || ROBOT.test(webblasare);
}

/** Första adressen i x-forwarded-for (Supabase sätter den), annars tomt. */
export function ipFran(huvuden: Headers): string {
  return (huvuden.get("x-forwarded-for") ?? "").split(",")[0].trim().slice(0, 64);
}

/** Sajtens anrop som ett besök, eller null om det inte håller formen. */
export function tolka(text: string): Besok | null {
  if (!text || text.length > MAX_BYTES) return null;
  let d: Record<string, unknown>;
  try { d = JSON.parse(text); } catch { return null; }
  if (typeof d !== "object" || d === null || Array.isArray(d)) return null;
  const projekt = String(d.projekt ?? "");
  const typ = d.typ === "kopklick" ? "kopklick" : d.typ === "sidvisning" ? "sidvisning" : null;
  const url = String(d.url ?? "");
  if (!SLUG.test(projekt) || !typ || !url.startsWith("https://") || url.length > 500) return null;
  const klick = typeof d.klick_id === "string" && KLICK.test(d.klick_id) ? d.klick_id : null;
  if (typ === "kopklick" && !klick) return null;
  const utm: Record<string, string> = {};
  const u = d.utm;
  if (u && typeof u === "object" && !Array.isArray(u)) {
    for (const k of ["source", "medium", "campaign", "content", "term"]) {
      const v = (u as Record<string, unknown>)[k];
      if (typeof v === "string" && v.trim()) utm[k] = v.trim().slice(0, 100);
    }
  }
  const referrer = typeof d.referrer === "string" && d.referrer ? d.referrer.slice(0, 500) : null;
  return { projekt, typ, url, referrer, utm, klick_id: klick };
}
