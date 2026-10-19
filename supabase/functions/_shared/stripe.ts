// Stripe API (form-kodat): bara ren logik, inget nätverk. Nyckeln (slaget
// stripe, en begränsad nyckel) skickas bara som Bearer-huvud. Zeus skapar
// produkter, priser, betallänkar och webhooken; pengar flyttas aldrig.

export const STRIPE_BAS = "https://api.stripe.com/v1";
// 089: asynkrona betalningar (Klarna, bankdragning) och tvister. När listan
// ändras uppdaterar Edge Function stripe webhooken hos Stripe.
export const HANDELSER = [
  "checkout.session.completed",
  "checkout.session.async_payment_succeeded",
  "checkout.session.async_payment_failed",
  "charge.refunded",
  "charge.dispute.created",
  "charge.dispute.closed",
];
export const HANDELSER_TEXT = HANDELSER.join(",");

export function form(par: [string, string | number][]): string {
  return par.map(([k, v]) => `${encodeURIComponent(k)}=${encodeURIComponent(String(v))}`).join("&");
}

export const webhookForm = (url: string) =>
  form([["url", url], ...HANDELSER.map((h) => ["enabled_events[]", h] as [string, string]),
        ["description", "Zeus: betalningar till board_revenue"]]);

export const handelserForm = () => form(HANDELSER.map((h) => ["enabled_events[]", h] as [string, string]));

export const produktForm = (namn: string, beskrivning: string, projekt: string) =>
  form([["name", namn.slice(0, 120)], ["description", beskrivning.slice(0, 500)], ["metadata[projekt_id]", projekt]]);

export const prisOk = (prisSek: number) => Number.isFinite(prisSek) && prisSek >= 5 && prisSek <= 50000;

/** Priset i öre; SEK och ett engångsköp. */
export function prisForm(produkt: string, prisSek: number): string {
  if (!prisOk(prisSek)) throw new Error("priset ska vara 5–50 000 kr");
  return form([["product", produkt], ["unit_amount", Math.round(prisSek * 100)], ["currency", "sek"]]);
}

export const lankForm = (pris: string, projekt: string) =>
  form([["line_items[0][price]", pris], ["line_items[0][quantity]", 1], ["metadata[projekt_id]", projekt]]);
