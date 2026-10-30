# Project Zeus — agentinstruktioner

Läs `CLAUDE.md`, `docs/SAMARBETE.md`, `docs/OVERLAMNING.md` och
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
- Merge eller drift kräver oberoende granskning av exakt sluthead, gröna
  obligatoriska kontroller och inga öppna blockerare.
- Kod-, workflow-, SQL- och runtime-diffar ska kodgranskas av Codex/ChatGPT
  eller Claude, separat från byggaren. Andra modeller får komplettera men inte
  ersätta den granskningen.
- Om ett försök misslyckas ska uppgiften omklassificeras och modell eller
  strategi väljas om. Gör aldrig en blind rerun.
- Den händelsestyrda Zeus-vakten (`VAKT-1`–`VAKT-6`) får merga en PR endast
  när exakt head är oförändrad sedan motpartens dokumenterade granskning, de
  fyra obligatoriska kontrollerna är gröna på samma head, inga blockerare är
  öppna (ett okvitterat P1-fynd är en blockerare), ändringen saknar SQL för
  produktion, publicering (allt Vercel bygger: `sites-admin/`, `ship/`,
  `admin/`) och ny kostnad (ordinarie CI-kostnad räknas inte), och vaktens egen kompletterande granskning inte har
  något blockerande fynd i säkerhet, data eller pengar. Den ersätter aldrig
  motpartsgranskningen, och ägarreserverade beslut ligger kvar hos ägaren.
- Pusha eller committa aldrig med ett GitHub-konto eller en commit-identitet
  (`git config user.email`) som inte är medlem i Vercel-teamet utan att först
  fråga Tobias (`docs/SAMARBETE.md`, Regler 7).

`docs/SAMARBETE.md` är den auktoritativa fulltexten. Den här filen får inte
användas för att försvaga budget-, säkerhets-, behörighets- eller driftgrindar.
