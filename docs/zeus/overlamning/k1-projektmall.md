# K1 · projektmall och publiceringsgrind

Gren codex/k1-projektmall, PR #1601. Bas main 4774dfd6 med #1607, #1604 och #1608. Exakt revision anges i PR-kommentaren. Tobias godkände K1 den 14 december 2026.

- Byggt i Zeus av Codex. Migration 466 med återställning, mallar, spärrar, namnkontroll och roller. Inga provsajter ändrade.
- Lokalt prövat i Chromium och PostgreSQL 17. 460–465 finns nu på main.
- Nätpolicyn nekar GET till Vattenstånd och Elpriskollen. Pant saknar verifierad adress. Inga publika gröna kvitton. PRV:s API-kontrakt behöver verifieras.
- Ägaren anger avsändare och klassning samt beslutar om ompublicering. Ingen merge, drift eller etikett för databaskörning. Separat granskning av Claude och Tobias merge av styrfilen krävs.

## Efter första granskningen

K1 kräver nu båda observationerna, lagrar kvitto i leveransbedömningen och binder namnkvittensen till förslagsversionen. Fråga och återupptagning provas i PostgreSQL. Återställningen behåller Mingles spärr och loggar versionshistoriken. De äldre självtesternas kontrollsummor är låsta både före och efter 466.

## Lokalt prov

Skapa en tjänst via template_files med ägarens ZEUS_AVSANDARE. Kör `python scripts/publiceringsgrind.py https://zeus-sol.vercel.app strategi.json kvitton --byggd byggkatalog`. Utelämna --byggd för publik GET. JSON-filen för ett enkelt prov innehåller `{"namn":"sol","projektklass":"prov","avsandare":"Testutgivare"}`. Ersätt testvärdet med beslutad avsändare. Spara katalogens kvitto och bilder för respektive observation.

I kedjan läses ägarens inställningar per slug ur ZEUS_STRATEGIER_JSON eller ZEUS_STRATEGIER/<slug>.json utanför projektrepot. Ange mottagare som lista med fullständiga HTTPS-adresser, lankar som adress till avsändare och loften som tillåtna textrader per pengar, geografi, data och agande. Ange beslutsreferenser för publiceringsbeslut, utan_erbjudande, dpia_beslut vid artikel9 och s11_beslut vid position. Använd data-handel för erbjudande, köpvillkor, ångerrätt och pris inklusive moms. Märk mätpunkter med data-matpunkt, data-kalla, data-tid (ISO med tidszon), data-enhet och data-referens. Visa uppgifterna i texten och ange kalla, licens, kallangivelse och maxalder_timmar i datakallor.json under kallor.

Två slags länkar behöver inte stå i ägarens lista. Betallänken som Zeus verktyg har sparat för projektet godtas exakt som den är sparad i `zeus_projekt_erbjudanden`. En datakälla vars villkor ber om en länk godtas när adressen står i `KALLANKAR` i `scripts/publiceringsgrind.py` och källans namn finns i projektets `datakallor.json`. En rad enbart i `datakallor.json` räcker inte, eftersom byggaren själv skriver den filen. En ny källa läggs till i `KALLANKAR` genom en granskad PR. Undantagen gäller i byggkedjan och vid projektslutet. En fristående körning av skriptet läser bara den angivna strategifilen och har dem inte.

Ägaren kan också godkänna textrader om pris, geografi, data och ägande utan att röra hemligheten ZEUS_STRATEGIER_JSON. `scripts/godkanda_loften.json` har projektets slug, ämnet och radens sha256 (`lofteskvitto` i `scripts/publiceringsgrind.py`). Repot är publikt, så själva raden skrivs aldrig där eller i PR:en. En ny post gäller när Tobias har mergat PR:en, och bara Tobias mergar en sådan PR. Raden måste stå ordagrant på sidan. Lägg inte in en kort prisrad som inte är publicerad: den går att gissa ur sin sha256.

Reglerna känner igen märkta löften och ett begränsat antal uttryck i fritext. Mottagare jämförs med registret utan provutskick. Kontrollplanen och exitvyn behöver en läsare respektive aggregerat underlag. Namnkön kräver först en verifierad ZEUS_PRV_SOK_API. Inget sådant värde har satts.

## Efter andra granskningen

Sista 431-svaret förbrukar planstoppet en gång oavsett svarsordning. Fristående releaseobservation kräver uttrycklig klass och skugglage satt till false. 10 av 10 K1-prov och 840 av 840 äldre delprov i det avgränsade lokala urvalet gick igenom. Okänd kontrollsumma stoppade migrationen. Båda jämförelserna gav samma två varningar från zeus_ddl_vakt om att larm inte kunde skrivas.

## CI-rättning 15 december

Tobias gav uppdraget att rätta #1601 på 031efa2d utan rebase. Kravprovet jämför hela RPC-tupeln i ordning, inklusive de två funktionerna från 466. En äldre självtestbas som saknar 343, 401 och 433 lämnas orörd före första schemaändringen. Saknas enbart 343 stoppar installationen. På fullständig bas verifierades sandlådans klass, spärr mot omklassning, rollback och ominstallation. Proben och docs/reviews är oförändrade. Se PR-texten för exakt revision och provresultat. Ingen merge eller drift.

## K1 runda 2 · 15 december

Tobias beslutade om minsta behörighet. Utgångspunkt 0522dd01, utan rebase. Projektklassningen i 466 är oförändrad. Inventeringen låser både projektbyggets och infrastrukturens blobbar och hemligheternas placering per steg. I byggsteget hämtas ZEUS_STRATEGIER_JSON från secrets. ZEUS_AVSANDARE förblir publik.

### Namnkontroll

Kön läses i ett eget steg. Endast namn, domän, förslags-id och version förs vidare via en tillfällig fil med umask 077. WHOIS och PRV körs utan databasnyckel. Ett tredje steg lämnar resultatet. Ägarens kvittens är fortsatt separat. Inga underlag eller kvitton laddas upp som artefakter.

Före aktivering behövs ägarstyrd konfiguration i zeus-cloud. Inga roller eller nycklar har satts i drift.

- ZEUS_NAMN_LAS_JWT och ZEUS_NAMN_SPARA_JWT är separata hemligheter för rollerna zeus_namn_las_466 och zeus_namn_spara_466. Supabase ska verifiera signatur och giltighet. Använd separata NOLOGIN-roller utan medlemskap i privilegierade roller. PostgREST:s authenticator behöver kunna växla till dem, med USAGE på public och utan direkta tabellrättigheter.
- Finns rollerna vid installationen ger 466 läsrollen EXECUTE på zeus_namnko_466() och skrivrollen EXECUTE på zeus_namnresultat_466(uuid,jsonb). Om rollerna saknas måste dessa rättigheter tilldelas separat före aktivering. Ingen av rollerna får kvittera. Ingen återgång till service_role.
- ZEUS_PUBLISHABLE_KEY är en publik Supabase-nyckel. ZEUS_PRV_SOK_API ska vara en verifierad sökadress under prv.se. Tom sökadress håller de tre stegen avstängda. Nycklar och hemligheter har inte skapats eller ändrats.

### PG16

När 343 saknas görs undantag bara i zeus_selftest_* där också 401 och 433 saknas. Övriga baser utan 343 får fel. Med 343 gäller vanliga beroende- och källkontroller. Nummerloopen i selftest.sh skjuter upp 466. Slutprov 433 i slut-1 kör produktforslag_433.sh som installerar 448, kör k1_466.sh och skriver ut 466 OK först efter lyckat prov. K1-provet kräver installerad funktion, tio delprov, separata rollrättigheter, återställning och ominstallation. Se PR-texten för revision och körresultat.

## G0 efter 460–465

G0 installerar 466 efter 464. Repokvittoprovet gör det i byggorderklonen efter #1607 och kräver alla tio K1-delprov. Källkontrollerna är oförändrade. Nätlösa prov använder mallens nya filer och en syntetisk avsändare. Juristens två rättningar gäller BK-B 6 och förbudet att ge juridiskt klartecken.

Före en separat beslutad installation måste de båda namnrollerna skapas, beviljas authenticator och få USAGE på public. JWT:erna ska signeras med projektets nyckel. Utökningsbara källor i stället för TJÄNSTER hör till ett senare uppdrag.

## Slutprov 392 i slut-3

Båda kravversionerna använder LocalRunner och en injicerad K1-fixtur för den simulerade releasen. 392 har ingen renderbar produkt. Ordinarie anrop använder fortfarande publiceringsgrinden. Vid importfel för Playwright skriver den ett underkänt kvitto för både bygge och publik sida. Negativa prov finns i cloud/test_projektslut_prov.py och cloud/test_production_release.py.

## Efter G1

Main behåller 472 efter 464. K1:s beroende på 464 ligger kvar. X7:s ordning i den fullständiga basen blir 464, 472 och 466. Se PR-kommentaren för provresultat på aktuell revision.
