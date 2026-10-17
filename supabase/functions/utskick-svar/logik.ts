// Händelser från Instantly (079): bara de fält databasen behöver, avkortade.
// Svarstexten är extern data; den sparas som utdrag och utlöser ingen åtgärd.

const FALT = ["event_type", "lead_email", "campaign_id", "step", "email_id", "email_account", "timestamp",
  "reply_text_snippet", "reply_text", "unibox_url"] as const;

export const HANTERAS = new Set(["email_sent", "email_bounced", "lead_unsubscribed", "reply_received"]);

export function rensa(body: unknown): Record<string, unknown> | null {
  if (!body || typeof body !== "object" || Array.isArray(body)) return null;
  const b = body as Record<string, unknown>;
  if (typeof b.event_type !== "string") return null;
  const ut: Record<string, unknown> = {};
  for (const f of FALT) {
    const v = b[f];
    if (typeof v === "string") ut[f] = v.slice(0, f === "reply_text" ? 2000 : 500);
    else if (typeof v === "number" && Number.isFinite(v)) ut[f] = v;
  }
  return ut;
}
