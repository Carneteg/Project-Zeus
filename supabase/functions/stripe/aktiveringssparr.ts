// Endast serverbestyrkt metadata. Ingen klientuppgift, nyckel eller åtkomst till tjänster.
export type Bindning = Readonly<{
  projekt_id: string;
  konto_id: string;
  miljo: "sandbox" | "live";
}>;

export function matchar(
  projekt: string,
  beslut: Bindning | null | undefined,
  vag: Bindning | null,
): boolean {
  return !!beslut && !!vag &&
    typeof projekt === "string" &&
    /^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/.test(projekt) &&
    projekt === beslut.projekt_id && projekt === vag.projekt_id &&
    typeof beslut.konto_id === "string" && /^acct_[A-Za-z0-9]+$/.test(beslut.konto_id) &&
    beslut.konto_id === vag.konto_id &&
    (beslut.miljo === "sandbox" || beslut.miljo === "live") &&
    beslut.miljo === vag.miljo;
}

// 2026-12-23: vägen för testläge. Ägaren svarar Ja på ett kort i Beslut
// (zeus_agarbeslut, kategori stripe_testlage) som namnger projekt, konto och
// miljö. Beslutet gäller bara när kontot i Zeus är samma sandlådekonto, aktivt
// och inte pausat. Skarpt läge har ingen väg här och förblir stängt.
export const TESTLAGE_KATEGORI = "stripe_testlage";

type Kort = { project_id?: unknown; status?: unknown; detaljer?: unknown } | null | undefined;
type Konto = { account_id?: unknown; mode?: unknown; active?: unknown; sales_paused?: unknown } | null | undefined;

export function testlageBeslut(projekt: string, kort: Kort, konto: Konto): Bindning | null {
  if (!kort || !konto || kort.status !== "ja" || kort.project_id !== projekt) return null;
  let d: { konto_id?: unknown; miljo?: unknown };
  try { d = JSON.parse(String(kort.detaljer ?? "")); } catch { return null; }
  if (typeof d !== "object" || d === null) return null;
  if (d.miljo !== "sandbox" || typeof d.konto_id !== "string" || !/^acct_[A-Za-z0-9]+$/.test(d.konto_id)) return null;
  if (konto.account_id !== d.konto_id || konto.mode !== "sandbox" || konto.active !== true || konto.sales_paused !== false) return null;
  return { projekt_id: projekt, konto_id: d.konto_id, miljo: "sandbox" };
}

/** Miljön som Stripe-nyckeln själv anger. Allt annat än en testnyckel är inte sandlåda. */
export function miljoForNyckel(key: string): "sandbox" | "live" | null {
  if (/^(sk|rk)_test_/.test(key)) return "sandbox";
  if (/^(sk|rk)_live_/.test(key)) return "live";
  return null;
}

/** De fyra sista tecknen, för felmeddelanden. Kontots id är ingen hemlighet men visas ändå kort. */
export const kontoHint = (id: unknown) => typeof id === "string" ? id.slice(-4) : "?";
