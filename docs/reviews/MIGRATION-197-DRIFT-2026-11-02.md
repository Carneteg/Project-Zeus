# Migration 197 i drift (2026-11-02)

**Migration:** `197_sjalvlakning_stoppvakt.sql`. Zeus löser ett stopp själv och säger till när han stannar.
- `zeus_sjalvlakning`, en trigger på `agent_tasks`, gäller ett bygguppdrag som stannar av en orsak som ett nytt försök kan lösa: byggaren slutade utan `klar`, varven tog slut eller tidsgränsen nåddes. Zeus kör då igen, högst `bygge.sjalv_omforsok` gånger (2). Det sista försöket görs med `koda-stor` och, om möjligt, en starkare byggare.
- `zeus_stoppvakt` körs med pg_cron `zeus-stoppvakt` var tionde minut. Den ställer en fråga i beslutskön (`fragat_av='stoppvakt'`, projekt, hög prioritet) i två fall:
  - ett uppdrag ligger kvar i felkön (båda arbetsytorna);
  - ett aktivt projekts nästa byggdel har stått still längre än `zeus.stoppvakt_timmar` (2).
- `zeus_stoppvakt_svar` verkställer ägarens svar direkt. Ja betyder Kör igen och nej betyder Avfärda.
- Ny tabell: `zeus_stoppvakt`. Bara databasen läser och skriver den.
- Två nya inställningar.
- 042:s felkö och `zeus_felko_atgard` är oförändrade.

**Källa:** main `5a55a0b` (#409), med grön CI.

**Fil:** md5 `dc09d9bbeb82eb5d6dd33d7e71b3b9c6`.

**Ja från Tobias 2026-11-02, i chatten:** "ja 197" (bygg), sedan "ja 408, ja 409 och ja 197". Beslutsköns rad: be1834de.

## Torrkörning

Claude körde inställningarna, tabellen och stoppvakten mot produktionen med `execute_sql`. Stoppvakten kördes en gång på riktiga data, och anropet avslutades sedan med `raise`, så ingenting sparades.

Stoppvakten skulle ha ställt 2 frågor:
- Polymorphic Del 2 (byggorder 7e38ca54), som ligger i felkön;
- det gamla skelettförsöket Del 1 (byggorder 1414d1d3).

Lokalt gav alla 105 självtester grönt.

## Drift

- version: `20261102064156`
- namn: `sjalvlakning_stoppvakt`
- installerad med `apply_migration`, med den mergade filen som den är
- pg_cron `zeus-stoppvakt` är schemalagd `*/10 * * * *`

## Kontroll efteråt

- **Självtest i drift:** `zeus_selftest_sjalvlakning` gav 6/6. Allt rullades tillbaka.
- **Lagrad SQL-text:** md5 `5abc81dd6fd08a2c1b7eebb7fd4406dd`. Det är filen utan sista radbrytningen, och innehållet är identiskt.
- **Säkerhetsrapport (advisors):** 13/0/110/1.
  - Den enda ökningen är 1 INFO under `rls_enabled_no_policy`, för `zeus_stoppvakt`.
  - Ökningen är avsiktlig. Tabellen har RLS påslaget men inga policyer, så ingen API-roll når den. Bara funktionerna (security definer) läser och skriver den.
  - Inga nya WARN, eftersom funktionerna inte är körbara för `authenticated`.
  - **Ny baslinje: 13/0/110/1.**

## Efter driften

Polymorphic Del 2 (uppdrag 5b150844) kördes igen med Tobias ja ("ja kör om Polymorphic del 2"). Byggarens rättning från #409 gäller nu. Om bygget stannar igen av samma orsak gör Zeus själv upp till två nya försök innan stoppvakten frågar.

## Inte ändrat
- Befintliga data, rättigheter och övriga funktioner.
