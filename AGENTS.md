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
- Räkna inte en modell som tillgänglig förrän anropsväg, prissnapshot eller
  budgetreservation och återrapporteringskanal är verifierade.
- Merge eller drift kräver oberoende granskning av exakt sluthead, gröna
  obligatoriska kontroller och inga öppna blockerare.
- Om ett försök misslyckas ska uppgiften omklassificeras och modell eller
  strategi väljas om. Gör aldrig en blind rerun.

`docs/SAMARBETE.md` är den auktoritativa fulltexten. Den här filen får inte
användas för att försvaga budget-, säkerhets-, behörighets- eller driftgrindar.
