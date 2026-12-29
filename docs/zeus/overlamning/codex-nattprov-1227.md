# codex-nattprov-1227

- Mål är att rätta de nio röda delproven från 27 december. Codex bygger och Claude är reserv.
- Gren codex/nattprov-1227 från 8703b850. Hämta aktuell SHA med git rev-parse HEAD.
- PG16 med X7:s migrationsordning, 406,75 kr syntetisk kostnad, återställning och ominstallation gav 59/59.
- Nästa steg är oberoende granskning, CI och separat driftbeslut. Återställ 519 före 513.
- Om kvarvarande utrymme verkligen tar slut ska provet fortsatt ge hinder.

Synkad med 0e44bef7 enligt #1243/8186071473. G0, X7, incidentprovet
och driftordningen lägger 519 efter 527. PG16-resultatet ovan gäller före
synken. Ny granskning på exakt head och därefter klar-for-merge enligt
koordinatorns klartecken för 519. Separat besked behövs för 518.

Efter granskning 8186173197 finns ett registrerat läsprov av de sju
slutkällorna. X7 kräver även dessa sju rader efter ominstallationen.
Driftverktyget hittar zeus_selftest_nattprov_519 utan extra driftpaket.
