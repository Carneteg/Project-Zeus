// Stripe API (form-kodat): bara ren logik, inget nätverk. Nyckeln (slaget
// stripe, en begränsad nyckel) skickas bara som Bearer-huvud. Zeus skapar
// produkter, priser, betallänkar och webhooken; pengar flyttas aldrig.

export const STRIPE_BAS = "https://api.stripe.com/v1";
// 089: asynkrona betalningar (Klarna, bankdragning) och tvister. När listan
// ändras uppdaterar Edge Function stripe webhooken hos Stripe.
// 453: invoice.paid är förnyelsen av ett månadsabonnemang (första månaden kommer i checkout.session.completed).
export const HANDELSER = [
  "checkout.session.completed",
  "checkout.session.async_payment_succeeded",
  "checkout.session.async_payment_failed",
  "charge.refunded",
  "charge.dispute.created",
  "charge.dispute.closed",
  "invoice.paid",
];
export const HANDELSER_TEXT = HANDELSER.join(",");

export function form(par: [string, string | number][]): string {
  return par.map(([k, v]) => `${encodeURIComponent(k)}=${encodeURIComponent(String(v))}`).join("&");
}

// 453: händelsernas form låses. Från 2025-03-31.basil saknar en faktura payment_intent, och då hittar en
// återbetalning eller tvist aldrig förnyelsen. Gäller en ny webhook; en befintlig behåller sin version.
export const WEBHOOK_API_VERSION = "2025-02-24.acacia";

export const webhookForm = (url: string) =>
  form([["url", url], ...HANDELSER.map((h) => ["enabled_events[]", h] as [string, string]),
        ["description", "Zeus: betalningar till board_revenue"], ["api_version", WEBHOOK_API_VERSION]]);

export const handelserForm = () => form(HANDELSER.map((h) => ["enabled_events[]", h] as [string, string]));

export const produktForm = (namn: string, beskrivning: string, projekt: string) =>
  form([["name", namn.slice(0, 120)], ["description", beskrivning.slice(0, 500)], ["metadata[projekt_id]", projekt]]);

export const prisOk = (prisSek: number) => Number.isFinite(prisSek) && prisSek >= 5 && prisSek <= 50000;

/** 453: engångsköp (standard) eller ett pris per månad, som Stripe gör till ett abonnemang via betallänken. */
export type Intervall = "engang" | "manad";
export const intervallOk = (v: unknown): v is Intervall => v === "engang" || v === "manad";

/** Priset i öre; SEK, och ett engångsköp eller ett månadspris. */
export function prisForm(produkt: string, prisSek: number, intervall: Intervall = "engang"): string {
  if (!prisOk(prisSek)) throw new Error("priset ska vara 5–50 000 kr");
  const par: [string, string | number][] = [["product", produkt], ["unit_amount", Math.round(prisSek * 100)], ["currency", "sek"]];
  if (intervall === "manad") par.push(["recurring[interval]", "month"]);
  return form(par);
}

export const lankForm = (pris: string, projekt: string) =>
  form([["line_items[0][price]", pris], ["line_items[0][quantity]", 1], ["metadata[projekt_id]", projekt]]);
