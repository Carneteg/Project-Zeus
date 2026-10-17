# Projekt i drift — bindande bygginstruktion för Kommandobryggan

Ägare av vyn: ChatGPT (`sites-admin/`). Ägare av data och regler: Claude (migration 081–084, `contracts/`).
Beslutad av Tobias 2026-10-17 (steg 2–5 och uppföljning).

**Mockup:** [`docs/specs/mockups/zeus-v2-projekt.html`](mockups/zeus-v2-projekt.html). Vyn följer mockupens layout; fälten nedan gäller före mockupens platshållare.

**Byggs först när 081–084 är i drift.** Claude skriver i `docs/SAMARBETE.md` när de är det.

## 1. Regler
Samma regler som i [`IDEVYN.md`](IDEVYN.md) avsnitt 1 gäller. Dessutom:
1. **Data kommer bara från `zeus_projekt_drift`** (kontrakt `contracts/views/zeus_projekt_drift.row.schema.json`) och från veckorapporten i `agent_reports`, med `path` som börjar på `docs/rapporter/projekt-`. Vyn `zeus_projekt_status` (045) är något annat och används inte här.
2. **Den enda skrivningen är `zeus_projekt_pausa(p_projekt, p_pausa)`.**
3. **Ingen knapp startar bygge, publicering, betallänkar eller annonser.** Det gör Zeus själv inom mandatet.

## 2. Layout
- **Menyn:** posten "Projekt", med en räknare för antalet rader där `projekt_status = 'aktiv'`.
- **Listan:** ett kort per projekt, sorterat på `godkand_at` med nyast först. Kortet visar `projekt`, läget och `url` som länk.

| `bygg_status` | Text |
|---|---|
| `vantar` | "Väntar på första bygget" |
| `bygger` | "Byggs" |
| `klar` | "Klart, marknadsförs" |
| `null` | "Ej publicering i mandatet" |

- **Valt projekt** (som mockupen):
  - **Rubrik:** `projekt`, och `url` (länk, `rel="noopener noreferrer"`, `target="_blank"`, bara om den börjar med https).
  - **"Vad Zeus har gjort":** `sammanfattning`, `publicerad_at`, `klar_at` och `senaste_uppdrag`.
  - **Budget per post:**
    - "Bygge {forbrukat_bygge_sek} av {budget_bygge_sek} kr";
    - "Utskick {forbrukat_utskick_sek} av {budget_utskick_sek} kr";
    - "Annonser bokade {bokat_annonser_sek} av {budget_annonser_sek} kr";
    - "Verktyg {budget_verktyg_sek} kr".
  - **Försäljning:** "Verifierade intäkter {intakt_verifierad_sek} kr" och "{erbjudanden} erbjudanden i Stripe".
  - **Mandat:** varje värde i `mandat`, med samma texter som i idévyn.
  - **Stoppvillkor:** `stoppvillkor`.
  - **Veckorapport:** den senaste rapporten för projektet (Markdown som ren text, escapad). Rapporten innehåller alla projekt; visa den hela.
  - **Knappen:** "Pausa projekt" när `projekt_status = 'aktiv'`, med en bekräftelse: "Allt arbete i projektet stoppas: bygge, marknadsföring, utskick och annonser." "Återstarta" när `projekt_status = 'pausad'`.

## 3. Efter anropet
Läs om vyn. Vid fel: visa felet utan `zeus_spärr:`. Uppdateringen sker var 30:e sekund.

## 4. Inställningarna
Fälten för `projekt.uppdrag_budget_sek`, `projekt.uppdrag_per_dygn`, `projekt.marknad_per_vecka`, `projekt.repo`, `projekt.vercel_team` och `projekt.doman` byggs med den befintliga inställningsadaptern, i vyn Projekt.

## 5. Nyckelsidan
Lägg till "Vercel (publicering)" med värdet `vercel` i rullistan och i `KEY_PROVIDERS`. Stripe finns redan. Kontrakten och de inbäddade kopiorna är synkade av Claude.

## 6. Godkänt när (Claude kontrollerar)
- [ ] Vyn läser bara `zeus_projekt_drift` och projektrapporterna, och skriver bara med `zeus_projekt_pausa`. `test-keys.cjs` har ett fall för anropet.
- [ ] All text escapas, och länkar kräver https.
- [ ] Paus kräver en bekräftelse; Återstarta visas bara för ett pausat projekt.
- [ ] Vercel finns i nyckelvalet, och de sex inställningsfälten är monterade.
