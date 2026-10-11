// Växelns kontrakt v1 (contracts/vaxel/). Kontraktstestet i
// tests/test_contracts.py kontrollerar att versionen här är samma som
// contracts/VERSION och att schemas/ är byte för byte lika med contracts/.

export const CONTRACT_VERSION = 1;

export const KLASSER = [
  "klassa", "sammanfatta", "skriva", "koda-liten",
  "koda-stor", "granska", "research", "bild/media",
] as const;
export type Klass = typeof KLASSER[number];

export const FEL_HTTP = {
  ogiltigt_anrop: 400,
  obehorig: 401,
  workspace_ej_tillaten: 403,
  isolering: 403,
  ingen_nyckel: 409,
  modell_last: 409,
  redan_kort: 409,
  budget_sparr: 402,
  leverantor_fel: 502,
  internt_fel: 500,
} as const;
export type Fel = keyof typeof FEL_HTTP;

// Den tunna versionen (spec v4 avsnitt 0.2): bara arbetsytan zeus.
export const TILLATNA_ARBETSYTOR = ["zeus"];

// Leverantörer som växeln kan anropa i den här versionen.
export const LEVERANTORER = ["anthropic"];
