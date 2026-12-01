# Elpriskollens fem produktprov

Zeus verifieringsspecialist kan pröva den release som ligger bakom den registrerade produktionsadressen efter att enskilda byggorder har fått sina kvitton. Det beslutade mandatet kommer från `zeus_projektmandat` för projekt `34892b56-244f-4bb0-b2f0-b39827af8644`, idébedömning `028e113d-b5b4-4f10-a711-d612bcba7d72`, den 23 november 2026. Rapporten innehåller de fem beslutade texterna ordagrant. [Projektets tidigare orderkvitton](https://github.com/Carneteg/Project-Zeus/issues/1134#issuecomment-7300512544) · [Verifieringsuppdraget](https://github.com/Carneteg/Project-Zeus/pull/1214)

| Krav | Observerbart utfall |
| --- | --- |
| K1 | Ren källrevision med statisk projektmall. En ny Chromiumprofil visar SE3. Användaren kan välja SE1–SE4 och behålla sitt val efter omladdning. Båda dygnens 24 timpriser matchar facit i öre/kWh. Båda publicerade dygnens verkliga API-svar på webbläsarens förfrågningar jämförs separat med sidan. En bekräftad 404 för morgondagen kräver synligt besked. |
| K2 | Olika kvartsvärden ger rätt timmedel. Exakt de tre billigaste timmarna, ett separat sammanhängande tretimmarsfönster och rätt aktuell timme har synliga markeringar. En andra dag har egna priser och saknar markering för aktuell timme. |
| K3 | En 404 för morgondagen visar när priserna kommer och dagens priser finns kvar. Vid 503, anslutningsfel och oläsbar JSON får användaren ett begripligt fel. Ohanterade promise-fel eller andra sidfel fäller provet. |
| K4 | Varje provad sidvisning ger ett riktigt browseranrop med `sendBeacon` till projektets besöksfunktion. Fångsten kontrollerar personuppgiftsmarkören i adressen, payloadens tillåtna fält, klientcookies, `Set-Cookie` och synlig källänk i sidfoten. Webbläsarprovet fångar utgående POST lokalt. En lagrad sidvisning kräver separat läskvitto. |
| K5 | Källrevisionens `npm test` körs i nätverksisolerad Docker. Tre separata mutationer måste fälla sakprov för timmedel, billigaste timmar respektive billigaste fönster. På 360 px kan användaren byta område och se priserna inom skärmbredden. Källa och webbläsartrafik kontrolleras för bibliotek och externa skript. |

## Körning

Hämta en ren checkout av `zeus-projekt/elpriskollen` på den fullständiga produktrevisionen. Kör från Zeus-repots rot. Verktyget förutsätter Chromium med aktiv processandlåda, Python med Playwright, Docker och samma Node-image som Zeus projektbyggare. Miljön för den betrodda Vercelläsaren behöver läsåtkomst till projektets registrerade team. [Releaseobservatören](codex-projekt-releaseobserver.md)

```bash
scope=(--team-id "$TEAM_ID" --project-id prj_CXVTv4RCVyMjOCkLPvnYz3BI41M7
       --repo-id 1474406672 --git-sha "$RELEASE_SHA" --alias zeus-elpriskollen.vercel.app)
python3 scripts/projekt_releaseobservation.py before "${scope[@]}" > fore.json
env -u VERCEL_READ_TOKEN python3 scripts/elpriskollen_helhetsprov.py probe \
  --before-file fore.json --checkout "$PRODUKTCHECKOUT" > prov.json
python3 scripts/projekt_releaseobservation.py after "${scope[@]}" --before-file fore.json > efter.json
python3 scripts/elpriskollen_helhetsprov.py report \
  --before-file fore.json --probe-file prov.json --after-file efter.json
```

Behåll filerna i den betrodda körningens eget arbetsutrymme. Vercels första svar ska vara `observed`, det andra `same_release`. Rapporten kontrollerar team, repo, commit, alias, release-ID, utrullning och tidsordning. Aliasbyte, saknad avläsning eller avvikande revision ger `inconclusive`. Ett observerat kravfel ger `fail`. En obekräftad del blir `unknown`. Formell 143-attest hör till den befintliga leveransgrinden.

Webbläsaren använder en granskad DOM-profil för releasen. Standardprofilen i `cloud/elpriskollen_browser.py` beskriver ett områdesval av typen `select`, separata dygnsbehållare, prisrader och markeringar. Lägg vid behov till `--profile profil.json` till `probe`. Filen har formen `{"schema_version":1,"git_sha":"<full produkt-SHA>","selectors":{"today":"#dagens-priser","tomorrow":"#morgondagens-priser"}}`. Varje fältnamn motsvarar en post i `PROFILE`. Prisfacit, klockslag och förväntade statusar kommer från provet. En rendering i exempelvis en canvas eller en annan typ av områdesval kräver en egen adapter. Den verkliga prisjämförelsen följer Stockholms tid även dagar med 23 eller 25 timmar och skiljer de två timmarna vid höstens tidsomställning.

## Kontrollerat i detta arbete

Det positiva och de avsiktligt felaktiga fallen kördes i riktig Chromium med lokala nätverkssvar. Negativa fall omfattar fel timmedel, fel publicerat morgondagspris, osynligt prisfönster, dolt felbesked eller sidfot samt en ogenomskinlig överlagring även när den släpper igenom musklick. Personuppgift i adressen, dubbla payloadfält, ett extra besöksanrop, cookie, saknad CORS och horisontell överbredd ger också utslag. Källprovet kördes dessutom med riktig isolerad Node/npm och tre separata mutationer. Kör de automatiska proven med `python3 -m unittest cloud.test_elpriskollen_browser cloud.test_elpriskollen_source cloud.test_elpriskollen_helhetsprov`.

GitHub-anslutningen kunde inte läsa produktrepot och Vercel-anslutningen kunde inte identifiera det registrerade produktionsprojektet. Den lokala Chromium-miljön saknade dessutom fungerande processandlåda för extern kod. Enbart lokalt författad HTML-fixtur kördes med teststartaren. Elpriskollens faktiska produktion och DOM-profil återstår att verifiera. Kvar för Zeus är att läsa en behörig release, kontrollera profil mot dess källrevision och köra proven.

## Mottagandet av en sidvisning

I en kastbar PostgreSQL 16 kontrollerar ett separat prov 091:s riktiga SQL-funktion samt läsningen som projektets ägare. Kör i samma lokala PG-miljö som Zeus DB-självprov. Följande kommandon återskapar den angivna testdatabasen och rullar tillbaka provraderna.

```bash
SELFTEST_DEL=bas ZEUS_TEST_DB=zeus_selftest_elpris_091 sh tests/db/selftest.sh
psql -X -v ON_ERROR_STOP=1 -d zeus_selftest_elpris_091 -f tests/db/elpriskollen_besok_091.sql
```

Den registrerade projektadressen och en ny provmarkör gav en avläsbar sidvisningsrad. En främmande Vercel-adress avvisades. Två identiska anrop gav två skilda rad-ID:n. I skarp verifiering behöver mottagarens läsare därför binda en enda ny rad till exakt projekt, typ `sidvisning`, sökväg `/`, färsk UTM-markör och tidsfönster mellan releaseobservationerna. 091 lagrar sökväg och markör. Vercels observationer och anropet från den registrerade produktionsadressen behövs för att knyta raden till rätt release. För en sådan körning används exempelvis `https://zeus-elpriskollen.vercel.app/?utm_source=zeus-helhetsprov&utm_content=<ny-slumpmarkör>`. Kontrollera att anropet har exakt den markören och läs `id, project_id, typ, sokvag, utm, created_at` från `public.zeus_projekt_besok` via projektets befintliga ägarläsning. Mottagaren svarar 204 även när ett anrop filtreras bort. Det isolerade mottagarprovet ger ingen produktionsrad.
