# Project Zeus — agentinstruktioner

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
- Merge eller drift kräver granskning av exakt head av den som inte byggde,
  gröna obligatoriska kontroller och inga öppna blockerare.
- Kod-, workflow-, SQL- och runtime-diffar ska granskas separat från byggaren.
  Claude är koordinator och granskare (ägarbeslut 2026-11-05; ersätter Kimi
  som koordinator från 2026-11-04, docs/plan/KOORDINERING-2026-11-04.md);
  Codex och ChatGPT tar inga pass längre.
- Modellernas roller (när, hur och varför en leverantör används, inklusive
  DeepSeek, Xiaomi MiMo och testarbetaren Qodo) står i
  `docs/specs/MODELLROLLER.md`: aldrig nycklar eller kunddata till en modell,
  utanför EU är tillåtet utom klassen `las-stor` (bara Vertex AI i EU), och
  byggaren är aldrig granskare.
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

## Nya migrationer

Skriv nya migrationer enligt mallen i `docs/zeus/DRIFT.md` ("Mall för nya migrationer"), så att driftflödet
`zeus-drift` kan köra dem utan människa:
- security definer har `set search_path = public, pg_temp` och `revoke all ... from public, anon, authenticated`
  direkt efter create, med samma signatur;
- grant till authenticated bara om första satsen är `if not public.is_admin() then raise ...; end if;`;
- självtest `zeus_selftest_*` har en inre rollback, revoke från alla fyra roller och ingen grant;
- ingen `delete` i funktionskroppar;
- skrivningar vid installationen bara i nya tabeller som filen skapar; triggers bara på dem;
- nya tabeller får `enable row level security` i samma fil; befintliga tabeller får bara `add column`;
- ett nytt migrationsnummer är högre än alla befintliga, och samma PR ändrar inga andra migrationer;
- `zeus_installningar`: bara nya nycklar (ensam literal); befintliga inställningar ändras aldrig av en
  BK-A-migration.

`scripts/drift_lint.py` visar i PR:en vad som stoppar och hur filen blir BK-A.

`docs/SAMARBETE.md` är den auktoritativa fulltexten. Den här filen får inte
användas för att försvaga budget-, säkerhets-, behörighets- eller driftgrindar.
