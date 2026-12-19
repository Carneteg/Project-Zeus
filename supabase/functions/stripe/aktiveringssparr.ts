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
