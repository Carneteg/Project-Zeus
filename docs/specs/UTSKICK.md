# Utskick — bindande bygginstruktion för Kommandobryggan

Ägare av vyn: ChatGPT (`sites-admin/`). Ägare av data och regler: Claude (migration 077/078, `contracts/`).
Beslutad av Tobias 2026-10-16: Zeus bygger en egen motsvarighet till AutoGTM. Utskick går bara till företag, med skydd. Första omgången granskas en gång per projekt, och sedan sköts allt automatiskt inom mandatet.

**Mockup (måste följas):** [`docs/specs/mockups/zeus-v2-utskick.html`](mockups/zeus-v2-utskick.html).

**Byggs först när 077 är körd i drift.** Tills dess finns varken vyn eller RPC:erna. Claude skriver i `docs/SAMARBETE.md` när de finns.

## 1. Regler som inte får brytas
Samma regler som i [`IDEVYN.md`](IDEVYN.md) avsnitt 1 gäller. Dessutom:
1. **Data kommer bara från vyn `zeus_utskick_status`** (kontrakt `contracts/views/zeus_utskick_status.row.schema.json`).
   - Läs aldrig `zeus_utskick_kampanjer`, `zeus_utskick_mottagare`, `zeus_utskick_mejl` eller `zeus_sparrlista`.
   - Vyn innehåller inga mottagaradresser, och Kommandobryggan visar inga.
2. **Ändringar görs bara med de tre RPC:erna:**
   - `zeus_utskick_avsandare`
   - `zeus_utskick_granska`
   - `zeus_utskick_pausa`

   Databasen är spärren för allt annat: enskild firma, privata adresser, spärrlistan, dagstaket, budgeten och avregistreringslänken.
3. **Inget skickas från Kommandobryggan.** Vyn startar inga utskick och har ingen knapp för att skicka nu.

## 2. Layout (som mockupen)
- **Menyn:** posten "Utskick" under "Projekt". Den har en räknare med antalet rader där `status = 'vantar_granskning'`, och räknaren döljs vid 0.
- **Kolumn 1, Kampanjer:** ett kort per rad, sorterat på `created_at` med nyast först. Kortet visar:
  - `projekt`;
  - läget (se nedan);
  - "{skickade} skickade · {svar} svar · {avregistrerade} avregistrerade".
- **Kolumn 2, Vald kampanj:**
  - Målgrupp: `malgrupp.beskrivning`, och "Land: SE".
  - Avsändare: `avsandare` med namn, företag, postadress och utskicksdomän. Saknas den visas formuläret i avsnitt 3.
  - De tre mejlen från `utkast`, i ordningen "Första mejlet", "Uppföljning efter 3 dagar" och "Uppföljning efter 7 dagar". Varje mejl visar ämne och text som ren text. Platshållarna `{{namn}}`, `{{foretag}}` och `{{avregistrera}}` visas som de står.
  - Siffror:
    - "Budget {budget_utskick_sek} kr, förbrukat {forbrukat_sek} kr";
    - "Dagstak {dagstak} mejl";
    - "{mottagare} mottagare".
  - Granskningsblocket (avsnitt 3) och nödstoppet (avsnitt 4).

| `status` | Text i listan |
|---|---|
| `utkast` | "Zeus skriver förslag" |
| `vantar_granskning` | "Väntar på din granskning" (orange) |
| `aktiv` | "Aktiv" (grön) |
| `pausad` | "Pausad" (grå) |
| `avslutad` | "Avslutad" (grå) |

## 3. Avsändare och granskning
**Avsändare** visas så länge `avsandare` är null och status inte är `avslutad`. Formuläret har fyra fält:
- namn (minst 2 tecken);
- företag (minst 2 tecken);
- postadress (minst 8 tecken);
- utskicksdomän (en domän, till exempel `kontakt.exempel.se`, med ledtexten "En separat domän, aldrig huvuddomänen").

Spara anropar `zeus_utskick_avsandare(p_kampanj, p_namn, p_foretag, p_adress, p_doman)`. Avsändaren står i varje mejl.

**Granskning** visas bara när `status = 'vantar_granskning'`. Rubriken är "Granska första omgången". Texten under rubriken: "Efter godkännandet skickar Zeus automatiskt inom budget och dagstak. Du kan pausa när som helst."
- **Godkänn utskick:** knappen är inaktiv tills avsändaren är satt. Den öppnar en bekräftelse med målgruppen, avsändaren, budgeten och dagstaket. Vid Bekräfta anropas `zeus_utskick_granska(p_kampanj, p_ok = true, p_kommentar = null)`.
- **Be om ändringar:** öppnar ett textfält, "Vad ska ändras?" (minst 10 tecken). Sedan anropas `zeus_utskick_granska(p_kampanj, p_ok = false, p_kommentar)`. Zeus skriver ett nytt förslag vid nästa dagliga körning.

När status är `aktiv` visas en kvittens med `granskad_at` och `granskning_kommentar`.

## 4. Nödstopp
- **Pausa utskick** visas när status är `aktiv`. Det sker efter en bekräftelse och anropar `zeus_utskick_pausa(p_kampanj, p_pausa = true)`.
- **Återuppta** visas när status är `pausad` och anropar `zeus_utskick_pausa(p_kampanj, p_pausa = false)`.

## 5. Efter varje anrop
Samma regler som i `IDEVYN.md` avsnitt 5:
- läs om vyn;
- visa felet utan prefixet `zeus_spärr:`;
- behåll det som Tobias har fyllt i.

Uppdateringen sker var 30:e sekund. Formulären ritas inte om under ifyllnad.

## 6. Godkänt när (Claude kontrollerar)
- [ ] Vyn läser bara `zeus_utskick_status` och skriver bara med de tre RPC:erna. `sites-access.json` följs, och `test-keys.cjs` har fall för alla tre.
- [ ] Godkänn utskick finns bara i läget `vantar_granskning`, kräver avsändare och har en bekräftelse.
- [ ] Ingen mottagaradress, ingen knapp för att skicka nu och ingen text som inte finns i vyn.
- [ ] Pausa och Återuppta visas bara i rätt läge.
- [ ] Layouten följer mockupen och staplas på mobil.
- [ ] `SITE_BUILD` och `version.json` är uppdaterade. Posten i SAMARBETE anger commit och vad som testats.

## 7. Tillägg 079: svar att hantera
**Byggs först när 079 är i drift.**
- Under kampanjerna finns ett block, "Svar att hantera", med data från vyn `zeus_utskick_svar_oppna` (kontrakt `contracts/views/zeus_utskick_svar_oppna.row.schema.json`). Raderna sorteras på `created_at` med nyast först.
- Varje rad visar:
  - `projekt` och `foretag`;
  - `epost`;
  - `utdrag`, som ren escapad text: det är mottagarens egen text och renderas aldrig som HTML;
  - länken "Öppna tråden" till `unibox_url`, med `rel="noopener noreferrer"` och `target="_blank"`, bara om värdet börjar med https;
  - knappen "Hanterat", som anropar `zeus_utskick_svar_hanterad(p_svar = svar_id)` och sedan läser om vyn.
- Menyposten "Utskick" får också räkna antalet rader i `zeus_utskick_svar_oppna`.
- Zeus svarar aldrig automatiskt. Tobias svarar själv i Instantly.
