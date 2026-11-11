# SQL 284 i produktion — 11 november 2026

#730 är mergad som `58465e7fbeaa89c864d4e2e66f13a29609da2605`, efter fyra
gröna kodjobb och kvalitet på exakt `85cd52219ef29643e3820e9be633a947b4c21c5c`.
Codex läsgranskade Claudes oförändrade SQL-payload. Tobias befintliga order
att merga och driftsätta #730 finns hashbundet i DRIFT_JA.json.

| Kontroll | Faktiskt utfall |
|---|---|
| Produktionsversion | `20261111141121 / 284_larm_utreds_inte_automatiskt` |
| Käll-SHA256 | `5c2da1426a4de9bc133b44c09a33f1e081a49a677dc888e08da607e3ed26d999` |
| Lagrad körtext md5 | `668bafc382fb17cf9ebb950d463e79d6`, exakt en statement |
| Körtext SHA256 | `9e88bde27a8b8d2063ba7ae8f6f7aa0fd72493d0d60d9466d50612fb079b24fe` |
| Produktionstorrkörning | 6/6, nonce/transaktionsvakt och tvingad rollback |
| Efterprov | 6/6, nonce/transaktionsvakt och tvingad rollback |
| Felrader i driftproven | Inga; samtliga tolv råa rader sparade |
| Startfunktionens kropp | `5823a0332eea202782cf62d09c11ecd0` → `6004b1d8ed8b322bd7e40af2b4cfa54b` |
| Ägare/ACL/config | Tidigare metadata bevarade; båda nya funktionerna postgres-only |
| DDL | Tre rader med egen markör, inga andra |
| Security-advisors | 20/0/157/1 före/efter; samma faktiska fynd |
| Performance/health | 170→170 / 0→0; samma faktiska fynd |

[Maskinkvitto med alla råa rader, metadata och DDL](MIGRATION-284-DRIFT-2026-11-11.json).
Advisorjämförelsen normaliserar bara observationstid och ordning, inte fyndinnehåll.

## Faktiskt städutfall

26 väntande utredningar avbröts och 82 ärenden stängdes med 284:s historiktext.
Inga pågående utredningar finns kvar för merge-/installationslarmen. Fyra
ärenden hos ägaren är fortfarande öppna. Inget raderades eller återstartades.
Nya larm från dessa två källor loggas utan automatisk utredning; andra källor
följer fortsatt befintlig incidentkedja.

Molnet är fortsatt pausat, budgeten 5 000 kr och inga aktiva byggen eller
faktiskt claimade uppdrag fanns vid slutkontrollen. Underhållsvakten använde
lock_timeout 1 s och statement_timeout 90 s. SQL 269/270 kördes inte.

## Metod och återställning

Dokumenterad direkt Supabase MCP enligt SAMARBETE.md användes. Ingen
Actions-installation eller ny automation påstås. Körtexten består av en
sanningsenlig MCP-/main-/ägarkvittomarkör, underhålls-/föreversionsvakter och
den oförändrade godkända SQL-filen. Efter torrkörningen återlästes originalkroppen,
inga nya hjälpare fanns och samma 26 väntande utredningar återstod.

253 registrerade tre korrekt markerade DDL-rader som incidentbrus eftersom
inget gällande beslutskösvar fanns på drift_migration. Markörerna och båda
incidentärendena bevaras. Inget ägarsvar fabricerades för att tysta vakten.

[Supabase-nativeprov och återställningskvitto](NATIVE-284-2026-11-11.md) ger
6/6, tretton städningsfixturer, sex mutanter samt exakt katalog-/radåterställning.
Det extra native-tvåsessionstillägget var inkonklusivt och räknas inte som
godkänt. Den ordinarie verkliga tvåsessionsregressionen i slut-CI är grön.

Full radparitet avser nativeprovets hela QA-rollback. Produktionsproven är
rollbackbundna med transaktionsvakt; de påstås inte ha jämfört alla tabellrader.
Rollbackfilen `supabase/rollback/284_larm_utreds_inte_automatiskt.sql`, SHA256
`91424680292b91b91f4a9063dcd24c4208edca93e3d9af6e110320fcccae6b9f`,
är verkligt nativeprovad men inte körd i produktion. Den återställer funktionen
och öppna loggrader, men återupplivar inte redan stängd eller avbruten historik.

Alla tillfälliga Supabase-grenar är borttagna. Inga externa modellkörningar
initierades av driftproven. Faktisk Supabase-/chatt-/CI-kostnad är okänd.
268, 285 och 271 installerades inte av detta pass. Codex budgetfixtur kräver
fortfarande Claude Codes granskning och slut-CI före sin egen merge/drift.
