# K1 · projektmall och publiceringsgrind

Gren codex/k1-projektmall, utkast #1601. Bas a36bf367. Exakt revision anges i PR-kommentaren. Tobias godkände K1 den 14 december 2026.

- Byggt i Zeus av Codex. Migration 466 med återställning, mallar, spärrar, namnkontroll och roller. Inga provsajter ändrade.
- Lokalt prövat i Chromium och PostgreSQL 17. Kontrollera alla tester igen efter rebase när 460–465 är mergade.
- Nätpolicyn nekar GET till Vattenstånd och Elpriskollen. Pant saknar verifierad adress. Inga publika gröna kvitton. PRV:s API-kontrakt behöver verifieras.
- Ägaren anger avsändare och klassning samt beslutar om ompublicering. Ingen merge, drift eller etikett för databaskörning. Separat granskning av Claude och Tobias merge av styrfilen krävs.

## Efter första granskningen

K1 kräver nu båda observationerna, lagrar kvitto i leveransbedömningen och binder namnkvittensen till förslagsversionen. Fråga och återupptagning provas i PostgreSQL. Återställningen behåller Mingles spärr och loggar versionshistoriken. De äldre självtesternas kontrollsummor är låsta både före och efter 466.

## Lokalt prov

Skapa en tjänst via template_files med ägarens ZEUS_AVSANDARE. Kör `python scripts/publiceringsgrind.py https://zeus-sol.vercel.app strategi.json kvitton --byggd byggkatalog`. Utelämna --byggd för publik GET. JSON-filen för ett enkelt prov innehåller `{"namn":"sol","projektklass":"prov","avsandare":"Testutgivare"}`. Ersätt testvärdet med beslutad avsändare. Spara katalogens kvitto och bilder för respektive observation.

I kedjan läses ägarens inställningar per slug ur ZEUS_STRATEGIER_JSON eller ZEUS_STRATEGIER/<slug>.json utanför projektrepot. Ange mottagare som lista med fullständiga HTTPS-adresser, lankar som adress till avsändare och loften som tillåtna textrader per pengar, geografi, data och agande. Ange beslutsreferenser för publiceringsbeslut, utan_erbjudande, dpia_beslut vid artikel9 och s11_beslut vid position. Använd data-handel för erbjudande, köpvillkor, ångerrätt och pris inklusive moms. Märk mätpunkter med data-matpunkt, data-kalla, data-tid (ISO med tidszon), data-enhet och data-referens. Visa uppgifterna i texten och ange kalla, licens, kallangivelse och maxalder_timmar i datakallor.json under kallor.

Reglerna känner igen märkta löften och ett begränsat antal uttryck i fritext. Mottagare jämförs med registret utan provutskick. Kontrollplanen och exitvyn behöver en läsare respektive aggregerat underlag. Namnkön kräver först en verifierad ZEUS_PRV_SOK_API. Inget sådant värde har satts.

## Efter andra granskningen

Sista 431-svaret förbrukar planstoppet en gång oavsett svarsordning. Fristående releaseobservation kräver uttrycklig klass och skugglage satt till false. 10 av 10 K1-prov och 840 av 840 äldre delprov i det avgränsade lokala urvalet gick igenom. Okänd kontrollsumma stoppade migrationen. Båda jämförelserna gav samma två varningar från zeus_ddl_vakt om att larm inte kunde skrivas.

## CI-rättning 15 december

Tobias gav uppdraget att rätta #1601 på 031efa2d utan rebase. Kravprovet jämför hela RPC-tupeln i ordning, inklusive de två funktionerna från 466. En äldre självtestbas som saknar 343, 401 och 433 lämnas orörd före första schemaändringen. Saknas enbart 343 stoppar installationen. På fullständig bas verifierades sandlådans klass, spärr mot omklassning, rollback och ominstallation. Proben och docs/reviews är oförändrade. Se PR-texten för exakt revision och provresultat. Ingen merge eller drift.
