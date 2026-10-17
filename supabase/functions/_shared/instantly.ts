// Instantly API v2 (developer.instantly.ai, kontrollerat 2026-10-17): bara
// ren logik här, inget nätverk. Nyckeln skickas alltid som Bearer-huvud och
// står aldrig i en adress eller ett svar.
//
// Utskicken (079): steg 1 läggs som lead i Zeus egen Instantly-kampanj (en per
// Zeus-kampanj, sekvensen är {{amne}}/{{text}}); steg 2 och 3 skickas som svar
// i samma tråd, så Zeus själv styr uppföljningen.

export const INSTANTLY_BAS = "https://api.instantly.ai/api/v2";

export function instantlyHeaders(key: string): Record<string, string> {
  return { Authorization: `Bearer ${key}`, "Content-Type": "application/json" };
}

/** Avsändarkonton ur inställningen utskick.instantly_konton (kommaseparerade). */
export function konton(setting: unknown): string[] {
  if (typeof setting !== "string") return [];
  return setting.split(",").map((s) => s.trim().toLowerCase()).filter((s) => /^[^@\s,]+@[^@\s,]+$/.test(s));
}

/** Zeus kampanj hos Instantly: vardagar 08–17 svensk tid, inga spårningar,
 *  stopp vid svar, ett steg med mejlets ämne och text som variabler. */
export function kampanjBody(projekt: string, avsandarkonton: string[], dagstak: number) {
  return {
    name: `Zeus: ${projekt}`.slice(0, 100),
    campaign_schedule: {
      schedules: [{
        name: "Vardagar",
        timing: { from: "08:00", to: "17:00" },
        days: { "0": false, "1": true, "2": true, "3": true, "4": true, "5": true, "6": false },
        // Instantlys lista saknar Europe/Stockholm; Belgrad har samma tidszon (CET/CEST).
        timezone: "Europe/Belgrade",
      }],
    },
    sequences: [{ steps: [{ type: "email", delay: 0, variants: [{ subject: "{{amne}}", body: "{{text}}" }] }] }],
    email_list: avsandarkonton,
    daily_limit: Math.max(1, Math.min(50, Math.floor(dagstak))),
    stop_on_reply: true,
    stop_on_auto_reply: false,
    link_tracking: false,
    open_tracking: false,
    insert_unsubscribe_header: true,
  };
}

/** Steg 1: en lead i Zeus kampanj. Variablerna är bara text (Instantlys krav). */
export function leadBody(kampanjId: string, m: { epost: string; foretag: string; webbplats?: string | null },
                         amne: string, html: string) {
  return {
    campaign: kampanjId,
    email: m.epost,
    company_name: m.foretag,
    ...(m.webbplats ? { website: m.webbplats } : {}),
    skip_if_in_campaign: true,
    custom_variables: { amne, text: html },
  };
}

/** Steg 2–3: svar i tråden på föregående mejl, från samma avsändarkonto. */
export function svarBody(foregaendeId: string, konto: string, amne: string, html: string, text: string) {
  return { reply_to_uuid: foregaendeId, eaccount: konto, subject: amne, body: { html, text } };
}

/** Webhooken: alla händelser till utskick-svar med Zeus hemliga huvud. */
export function webhookBody(url: string, huvud: string) {
  return { name: "Zeus utskick", target_hook_url: url, event_type: "all_events", headers: { "x-zeus-huvud": huvud } };
}

export const blockBody = (epost: string) => ({ bl_value: epost });
