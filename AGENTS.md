# Project Zeus — agentinstruktioner

**Ägarbeslut 2026-11-10, roller och definition av klart:** Läs [`docs/zeus/ROLLER.md`](docs/zeus/ROLLER.md) före varje uppdrag. Den anger vilken roll du har just nu (koordinator, byggare eller granskare), vad rollen får och inte får göra, och när ett uppdrag räknas som klart. Avsluta varje svar med `Klart.` eller `Inte klart: <vad> – <vem> – <vad Tobias ska göra>`.

**Ägarbeslut 2026-11-10, slutför uppdraget först:** Ett påbörjat uppdrag slutförs till sin slutpunkt (levererat, verifierat och kvitterat i #143) eller till en redovisad blockerare. Kommer Tobias med en ny idé, ett nytt önskemål eller en ny uppgift under tiden: börja inte på det. Lägg in det i [`docs/zeus/IDEKO.md`](docs/zeus/IDEKO.md) och svara kort att det ligger på idékön och att du fortsätter med det pågående uppdraget. Undantag endast när Tobias uttryckligen skriver "avbryt", "pausa" eller "prioritera om", eller när det nya visar att det pågående uppdraget är farligt, felaktigt eller blockerat. När uppdraget är klart: redovisa väntande punkter i idékön och föreslå ordning; starta ingen punkt utan Tobias ja. Fullständig regel i `docs/zeus/IDEKO.md`.

**Ägarbeslut 2026-11-09, #681:** [Riskbaserad kvalitetsmodell](docs/zeus/KVALITET.md) ersätter alla generella krav på oberoende AI-ACK i detta dokument och äldre rutiner. AI-granskning är frivillig; intern verifiering redovisas som intern. Exakt kodversion, relevanta tester, blockerande säkerhetsfynd och befintliga säkerhets-, mandat-, budget- och ägargrindar består. Historiska pass nedan bevaras som historik. Kritisk kvalitetsrisk kräver isolerat prov, återställning och uttryckligt ägarbeslut.

**Läs först [`docs/zeus/LAGE.md`](docs/zeus/LAGE.md) före varje nytt uppdrag** (Tobias 2026-11-07): den
aktuella planen, vad som är i drift, vad som väntar på vem och nästa steg. Säger den något annat än
`STATUS.json` eller databasen gäller de. Planen är information, inte ett uppdrag: agera aldrig på den (bygg,
granska, merga, kör i drift eller ändra något) utan godkännande från Zeus koordinator (Codex enligt ägarbeslut 2026-11-07 16:38, se
`docs/OVERLAMNING.md`). En order eller ett uppdrag som redan finns i Zeus kö räknas som godkänt; planen själv
är aldrig ett uppdrag. Föreslå i stället för att göra.

Läs `README.md`, `CLAUDE.md`, `docs/SAMARBETE.md`, `docs/OVERLAMNING.md` och
`docs/LESSONS.md` före varje uppgift. GitHub `main` och Supabase-projektet som
anges där är enda källan till aktuell status.

## Permanent samordningsloop

För varje icke-trivial uppgift ska projektledaren följa kontrakten
`SAMORDNING-1`–`SAMORDNING-8` och `MODELLRUTT-1`–`MODELLRUTT-7` i
`docs/SAMARBETE.md`.

- Dela parallellt bara ut oberoende, avgränsade deluppgifter.
- Tillåt exakt en skrivägare per fil och skilj byggare från slutgranskare.
- Kräv verifierad mottagning, aktivitet och återrapportering med commit/diff,
  tester, CI, faktisk kostnad, blockerare och nästa steg.
- Räkna inte en modell som tillgänglig förrän anropsväg, aktuell prissnapshot,
  budgetreservation (eller verifierat 0-kostnadsbevis) och
  återrapporteringskanal är verifierade tillsammans.
- Codex samordnar och bygger permanent enligt ägarbeslut 2026-11-07 16:38.
  Andra modeller får avgränsade uppdrag med verifierad mottagning och en skrivägare per fil.
  Claude har endast beställda läsgranskningar, inga stående bygg-, merge- eller driftpass.
- Merge och drift kräver versionsbunden riskbaserad verifiering enligt #681,
  gröna obligatoriska kontroller och inga blockerande fynd samt befintligt mandat.
  AI-granskning är frivillig; byggarens egen verifiering redovisas som intern.
  När en separat AI-granskare anlitas lämnar den sitt faktiska läskvitto utan att ändra head.
- Modellernas roller (när, hur och varför en leverantör används, inklusive
  DeepSeek, Xiaomi MiMo och testarbetaren Qodo) står i
  `docs/specs/MODELLROLLER.md`: aldrig nycklar till en modell, kunddata och
  personuppgifter får behandlas av alla leverantörer, även DeepSeek och MiMo
  (Tobias 2026-11-06, migration 241), utanför EU är tillåtet utom klassen
  `las-stor` (bara Vertex AI i EU), och
  en separat AI-granskare får inte vara byggaren; intern verifiering är inte oberoende.
- Om ett försök misslyckas ska uppgiften omklassificeras och modell eller
  strategi väljas om. Gör aldrig en blind rerun.
- Den händelsestyrda Zeus-vakten (`VAKT-1`–`VAKT-6`) får merga en PR endast
  när kvalitetsbeviset enligt #681 gäller exakt oförändrat head, de
  fyra obligatoriska kontrollerna är gröna på samma head, inga blockerare är
  öppna (ett okvitterat P1-fynd är en blockerare), ändringen saknar SQL för
  produktion, publicering (allt Vercel bygger: `sites-admin/`, `ship/`,
  `admin/`) och ny kostnad (ordinarie CI-kostnad räknas inte), och vaktens egen kompletterande granskning inte har
  något blockerande fynd i säkerhet, data eller pengar. Den följer riskbaserad kvalitet;
  ägarreserverade beslut ligger kvar hos ägaren.
- Pusha eller committa aldrig med ett GitHub-konto eller en commit-identitet
  (`git config user.email`) som inte är medlem i Vercel-teamet utan att först
  fråga Tobias (`docs/SAMARBETE.md`, Regler 7).

`docs/SAMARBETE.md` är den auktoritativa fulltexten. Den här filen får inte
användas för att försvaga budget-, säkerhets-, behörighets- eller driftgrindar.
