# Kommandobryggan — djupanalys 8 november 2026

Insamling: 14:21–15:02 UTC (15:21–16:02 svensk tid), endast Zeus `zxxxmxrhvhxpvgqebqhb`. Kodbas: `main@9a78c29`. Varje värde är en daterad avläsning, inte ett löfte om fortsatt grön drift. Maskinläsbart underlag: [evidence.json](KOMMANDOBRYGGAN-2026-11-08.evidence.json).

## 1. Utredningsloopen

**429-fallback fungerar i ett verifierat driftprov; terminal eskalering saknas.** #652:s slutkvitto visar Mistral 429 → schemalagt leverantörsbyte till Gemini Vertex → godkänt svar. Ingen manuell övergång mellan modellförsöken. Slutlig bokförd provkostnad är **0,0896 kr** (den korrigerar mellanavläsningen 0,0763). Bevis: [fallback och svar](https://github.com/Carneteg/Project-Zeus/pull/652#issuecomment-6718180789), [slutlig kostnad](https://github.com/Carneteg/Project-Zeus/pull/652#issuecomment-6718182151).

Uppgiften om 37 körningar kan inte likställas med 37 olika utredningsförsök med samma fel. Vid denna läsning finns **33 misslyckade utredningsrader senaste 24 timmarna**, varav **8** med exakt `utredning_modell_otillganglig (taktgrans)`. Ett annat tidsfönster eller körningsräkning kan ge 37; det ursprungliga körningsunderlaget har inte tillhandahållits.

| Felgrupp vid avläsningen | Antal |
|---|---:|
| 429, strukturerad | 8 |
| 409, ingen kompatibel modell | 7 |
| 429, äldre generellt 502-fel | 3 |
| Tomt taskfel | 2 |
| Verifieringen underkände utredningen | 12 |
| 402, saldo | 1 |

Databasens `zeus_utredning_avsluta` ställer efter sista felet bara en riktningsfråga om en byggorder finns i `zeus_utredning_hall`. Fristående incidenter blir därför kvar som loggade. Av 43 öppna ärenden har 28 två misslyckade utredningar. Nyckelhindret i `zeus_utredning_starta` markerar också ägarbehov utan att fråga.

Rättning: [#664, migration 269](https://github.com/Carneteg/Project-Zeus/pull/664), exakt head `ae0f9a0dfd5d80c042ce2b0e02f2b2a8018f1dcd`. En låst, deduplicerad fråga per ärende med fast diagnos, rekommendation och rätt beslutsklass. Befintligt svep hittar gamla slutstopp utan nya modellförsök. Tvåförsöksgränsen, budget och reserverad/osäker kostnad ändras inte. Ett ja sparar prioriteringen; åtgärden måste genomföras manuellt och inga modellförsök startas av svaret. **Byggd och verifierad i CI (samtliga fyra obligatoriska jobb gröna), ännu inte driftsatt.** Qodo har inga öppna fynd på denna head; Gemini-ACK saknas.

## 2. Beslutskön

Direkt läsning av `zeus_beslutsko`: **0** rader. Ingen `vantar` eller `ja` i `zeus_agarbeslut`. Hem har alltså stöd för nollan vid denna läsning.

Utveckling läser hela `zeus_agarbeslut` med ett stängt kontrakt som saknar `rekommendation`, `risk`, `alternativ` och `bunt`. Databasen returnerar de kolumnerna, så klienten avvisar hela läsningen. Dess räknare räknar dessutom gamla arbetsrader, inte den faktiska kön.

Rättning: [#665](https://github.com/Carneteg/Project-Zeus/pull/665). Samma kontrakterade kökälla som Hem och Beslutskön, oavsett arbetsområdesfilter. Köfel visas som okänt. Stoppat eller ägarberoende arbete behåller sin egen detaljlista utan att kallas frågor. Kontraktet tillåter de JSON-alternativ databasen faktiskt godtar. Regression: sex gamla arbetsrader + tom kö → **0 frågor**; läsfel → **okänt**. **Byggd och riktat klienttestad, ännu inte driftsatt.**

## 3. Polymorphic

Projekt `14ba21a7`: **ingen sparad baslinjerapport**. Analys `1193d9c7` är avbruten efter `max_tokens` med mall v1. Underlagskön har `behovs=false`, ingen pågående omgång. Stoppvaktens fråga `12e5afc9` är `misslyckad` med felet att planering väntar på Proceed/Adjust.

Det finns alltså ingen färdig rapport att svara Proceed på. Att bara återställa en Proceed-knapp vore fel.

Rättning: [#666, migration 270](https://github.com/Carneteg/Project-Zeus/pull/666), efter #664. En konkret fråga om **ny baslinje**; bara ägarens riktiga ja beställer omläsning via befintlig ägarfunktion. Den nya rapporten kräver sedan ett eget Proceed. En färdig rapport som saknar sin fråga får sin riktiga Proceed/Adjust-fråga återställd. Pausad cell eller redan beställd/pågående läsning ger ingen ny fråga. **Byggd, ännu inte driftsatt eller godkänd i grenprov.**

## 4. Zeus egen cell och budget

**Inget av 75/250/500 kr är ett aktivt eget celltak. Hela Zeus delar 5 000 kr per månad.**

| Avläst belopp | Verklig betydelse | Åtgärd |
|---|---|---|
| 75 kr | Historisk byggplan, återges som budget av ekonomivyn | Visa inte som aktivt celltak |
| 250 kr | Äldre `sjalvbygge.pilot_budget_sek` | Ta bort från aktiv budgetvisning; bevara historik |
| 500 kr | Äldre `sjalvbygge.budget_sek` | Ta bort från aktiv budgetvisning; bevara historik |
| **5 000 kr** | Aktuellt `budget.manadstak_totalt_sek` | Enda gemensamma taket, inte 5 000 per cell |

Bevis: driftens `zeus_byggplan_kvar` returnerar obegränsad cellåterstod när `zeus_smatak_prov()` är false; `zeus_sjalvbygge_plan_budget_guard` returnerar direkt i vanlig drift. Det är migration 252:s befintliga policy, ingen ny budgethöjning. UI-rättningen identifierar egen cell via databasens `project-zeus`-slug, inte namn eller hårdkodat ID, och visar **delar totaltaket**. Lässidan ändrar inga budget- eller historikrader.

## 5. De 10 röda självtesterna

Senaste nattens logg: **8 november 03:15 svensk tid**. **10 sviter, 62 fallerade assertioner.** Ingen ny full produktionskörning har gjorts för att skriva över nattens bevis. Orsaker som inte är isolerade är uttryckligen markerade; ett misstänkt fixturfel friskförklarar inte funktionen.

| Självtest | Grönt/totalt | Orsak / vad beviset säger | Åtgärd |
|---|---:|---|---|
| `zeus_selftest_byggorder_budget_229` | 23/26 | Urvalet hittar ingen ledig modell och återstående prov väntar. Exakt fördelning mellan katalog/nyckelstatus och provfixtur är inte isolerad. | Isolera modell-, pris- och tillgänglighetsfixturen i en återställd transaktion. Bevisa samma budget-/väntescenarier utan att ändra grinden. |
| `zeus_selftest_installningar` | 18/19 | Testet försöker ersätta endast en arbetsytas Vertex-nyckel trots delad nyckelgrupp; den nya spärren avvisar det. | Skapa en egen isolerad testgrupp, pröva JSON-formatet där och behåll separat prov att delad nyckel inte ändras ensidigt. |
| `zeus_selftest_larande` | 5/7 | Testtexten visar att tidigare lärdomar/förslag påverkar förväntat antal (7 mönster ger 9). Miljöberoende fixtur är en stark hypotes, inte ett färdigt driftbevis. | Avgränsa testets egna utfall, dygn och hypoteser; återkör idempotens och fem-förslag-gränsen i isolerad kopia. |
| `zeus_selftest_larande_kontroll` | 9/10 | board_budget_status stämmer inte med testets förväntade globala total. Det är ännu inte isolerat om felet finns i summeringen eller fixturen. | Stäm av verkliga budgetposter, köp och reservationer över arbetsytorna i ett återställt scenario. Behåll röd budgetgrind tills orsaken är bevisad. |
| `zeus_selftest_nyckel_till_arbetsyta_248` | 2/17 | 15 delprov faller före sin avsedda kontroll: befintlig delad AI Studio-/Anthropic-grupp ersätts ensidigt i testets uppställning. | Använd egna syntetiska nyckelgrupper; kör alla kopierings-, ersättnings-, idempotens- och ägarspärrprov. Ändra inga riktiga nycklar för att få grönt. |
| `zeus_selftest_nyckelkontroll` | 2/3 | Uppställningen försöker ändra en delad Anthropic-nyckel via den gamla ensamma sparvägen. | Separera testets Vault-grupp från driftens delade nycklar; pröva statuskontrollen och att värdet aldrig returneras. |
| `zeus_selftest_nyckelsidan` | 1/2 | Den gamla sparfixturen försöker ersätta en OpenAI-nyckel som delas mellan fem arbetsytor. | Isolera testgruppen och bevara avvisningen för ensidig ändring av verkligt delade nycklar. |
| `zeus_selftest_nycklar` | 8/9 | Isoleringstestet säger att Mingles nyckel kunde läsas för Aurefold. Avsiktligt delad grupp kan förklara det, men en säkerhetsbrist får inte avfärdas på det antagandet. | Pröva två uttryckligen skilda grupper och en avsiktligt delad grupp. Kräv att obehörig arbetsyta nekas före friskförklaring. |
| `zeus_selftest_trappan_227` | 5/23 | Den aktuella katalogen väljer bland annat billigare Xiaomi MiMo där testet räknar med Sonnet/Kimi. Det ändrar även antagandet att alla leverantörer är upptagna. | Frys testets modellmängd/priser i fixturen och pröva väntan, ledig leverantör, högre nivå och omförsöksgränser med dagens implementation. |
| `zeus_selftest_utforska_226` | 17/36 | Utforskningsproven faller på modellval/fixtur efter katalogändringar; 19 assertioner är röda. Rotorsaken är ännu inte verifierad med en isolerad återkörning. | Isolera modeller, priser och historik; pröva utforskning, ägarval och billigaste godkända väg utan att byta förväntat beteende för att bli grön. |

**Separat nytillkommen testdrift:** `zeus_selftest_totaltak_255` var 1/1 vid nattkörningen, före budgetändringen. Testet kodar det gamla 10 000-beslutet. Förslaget 268 i [#660](https://github.com/Carneteg/Project-Zeus/pull/660) rättar testförväntningen till 5 000; det får inte återställa budgeten till 10 000. Det är inte en av nattens tio röda sviter.

## De 9 raderna märkta fel_nyckel

Detta är **9 nyckelrader, inte 9 olika leverantörer**. Endast metadata har lästs; inga nyckelvärden eller Vault-hemligheter har hämtats. Kontrollerna är daterade, inte nya levande API-prov.

| Nyckelrad | Leverantör / arbetsyta | Senast observerat | Orsak | Åtgärd |
|---|---|---|---|---|
| `68b13f30-948e-4a98-8616-14355e0cf5bf` | composio / zeus | 2026-11-06 15:39:20.714413+00 | composio: nyckeln avvisades (401) | Ägaren verifierar rätt anslutning och ersätter vid behov på Nycklar; kontrollera sedan behörigt API-anrop. |
| `28c05b5a-1f46-4ced-ad36-02b2c761b7d9` | deepinfra / zeus | 2026-10-23 15:56:55.159209+00 | deepinfra: nyckeln avvisades (401) | Kontrollera rätt nyckelgrupp och adapterstöd innan nytt prov; 401 är senaste kontrollens observation. |
| `f064e0df-2560-466e-9f3a-72706fa21751` | deepinfra / zeus | 2026-11-06 15:39:18.918105+00 | deepinfra: nyckeln avvisades (401) | Kontrollera rätt nyckelgrupp och adapterstöd innan nytt prov; 401 är senaste kontrollens observation. |
| `a51174bc-3ff0-4fc0-9738-c1f41a6e418a` | deepseek / zeus | 2026-11-06 15:39:15.306127+00 | deepseek: nyckeln avvisades (401) | Jämför rätt aktiv nyckelgrupp med senaste saldo-/anropsbevis; fyll inte på eller byt nyckel på antagande. |
| `bcb97fcd-1202-4f79-ab87-c25041ec783b` | deepseek / zeus | 2026-11-06 15:39:14.491308+00 | deepseek: nyckeln avvisades (401) | Jämför rätt aktiv nyckelgrupp med senaste saldo-/anropsbevis; fyll inte på eller byt nyckel på antagande. |
| `97b024b6-dafd-422e-b925-c450cbc6d221` | stripe / zeus | 2026-11-06 15:39:22.906395+00 | stripe: nyckeln avvisades (403) | Kontrollera rätt kontos begränsade läsrättigheter; 403 bevisar inte ensamt ogiltigt nyckelvärde. |
| `d22454cd-044e-4f70-8b5b-e3c308b362e3` | supabase / zeus | 2026-11-06 06:19:12.654841+00 | supabase: nyckeln avvisades (401) | Kontrollera nyckeltyp, projekt och tillåten endpoint. Arkivera/ersätt gammal dubblett först efter verifiering. |
| `5d18201f-10e4-4fb1-bc7b-4daa7e6fc660` | supabase / zeus | 2026-11-06 15:36:42.358489+00 | supabase: nyckeln avvisades (401) | Kontrollera nyckeltyp, projekt och tillåten endpoint. Arkivera/ersätt gammal dubblett först efter verifiering. |
| `8ef627fc-1c33-4532-881e-2ad0436b2489` | supabase / zeus | 2026-11-06 06:19:59.512194+00 | supabase: nyckeln avvisades (401) | Kontrollera nyckeltyp, projekt och tillåten endpoint. Arkivera/ersätt gammal dubblett först efter verifiering. |

Utanför dessa nio finns **2 saldo_slut** (DeepSeek 402 och Instantly 402) samt **3 okant** (Supabase utan automatisk kontroll). De är varken verifierat fungerande eller felaktiga nycklar. Inga pengar har flyttats och inga nycklar har ändrats.

## De 5 migrationerna i driftlarmet

Avläst rapport `zeus_drift_rapporter` 8 november 14:50:46 svensk tid; databasens egen `zeus_drift_migrationer_saknas` returnerar exakt följande fem. Filernas ID saknas i migrationsloggen. Att funktioner finns i senare versioner bevisar **inte** en revisionsmässigt korrekt installation av hela originalfilen.

| Larmad migration | Orsak / kontrollerat nuläge | Åtgärd |
|---|---|---|
| 228 `personuppgifter_nya_leverantorer` | Saknad migrationsrad. Datakategorifunktion finns; senaste relevanta test 9/9. | Spåra DDL och senare överskrivningar, dokumentera faktisk funktion och installation. Kör inte om den äldre säkerhetspolicyn blint. |
| 229 `byggorder_budget` | Saknad migrationsrad. Budgetfunktion finns; nattens test 23/26. | Rätta/isolerat verifiera de tre röda fallen och jämför med senare 252/261-definitioner före historiesanering. |
| 230 `nasta_steg` | Saknad migrationsrad. `zeus_byggplan_gallande` finns; nattens test 9/9. | Återställ verifierbar migrationsproveniens med DDL-/funktionshashar och korrekt markör, utan att starta nya planer. |
| 241 `deepseek_mimo_utan_sparr` | Saknad migrationsrad. Nuvarande modellfunktion finns; nattens test 7/7. | Stäm av faktiskt klass-/leverantörsfilter och källkod mot senare migrationer; skapa korrekt revisionskvitto före statusändring. |
| 245 `korningstak` | Saknad migrationsrad. Försökstaksfunktioner finns; nattens test 11/11. | Jämför exakt nuvarande definition efter 249/251/252, tidsgränser och återförsök; rätta historiken först med bevis. |

Funktionsfingeravtryck finns i evidence.json. Jag har **inte** lagt till påhittade migrationsrader eller kört om dessa fem. Planerade 131/222 och bokföringen av redan installerade 266 är separata frågor; de ska inte blandas ihop med de fem som just detta larm visar.

## 6. Texter och faktisk roadmap

UI-förslaget rättar totaltak till 5 000, Codex till samordnare och Gemini till oberoende granskare. Gamla tekniska RPC-/agent-ID:n behålls för kompatibilitet. Historiska svar märks Svar och tillskrivs inte Codex. Obevisad svarstid tas bort.

Den nuvarande Zeus-roadmapen har **28 byggda och 33 planerade poster, ingen pågående post**. Den kan därför inte representera dagens öppna rättnings-PR:er. Rättningen visar aktuell GitHub-/backloggsynk med tid och bevis, separat från de långsiktiga posterna. En öppen PR betyder byggd, inte driftsatt.

## Leveransgrind och ansvar

- **Codex:** ensam skrivägare och samordnare för detta uppdrag.
- **Qodo:** kompletterande faktiska granskningar; hittade fel har rättats och regressioner lagts till.
- **Gemini Code Assist:** exakt-head-granskning begärd. En begäran är inte en mottagningskvittens eller ACK.
- **Ingen ny merge eller produktionsmigration i detta pass.** C-listan och migrationsdrift väntar Tobias. Grenprov/rollbackprov återstår; första grenbekräftelsen löpte ut utan skapad gren.
- **Klientkontroller:** elva berörda testprogram och byggkontroll gröna lokalt. Full kontraktskontroll körs i CI; den begränsade lokala kodkopian saknar äldre migrationer/Edge-filer och kan inte köra hela den kontrollen.
- **Kostnad:** nya direkta modell-API-anrop 0 kr; chatt, CI, granskning och eventuell gren är okända, inte noll. Det tidigare avgränsade fallbackprovet kostade bokfört 0,0896 kr.

Slutliga heads, CI och granskning uppdateras på respektive PR. De här kodförslagen utgör inte en friskförklaring av Zeus.


## Leveransbeslut 8 november, kvotstopp

Tobias: ”skippa gemini och pusha till drift idag då det är kvotstopp uppenbarlien, gäller även 665 när det ärklart”. Det är ett avgränsat undantag från väntan på Gemini för #665/#674, inte en egen ACK eller permanent policyändring. Fyra gröna obligatoriska kontroller krävs på den nya kodversionen. Qodos faktiska omgranskning och öppna fynd redovisas separat.

Qodos kvarstående läsfel rättas: en nekad, tom, felaktig eller tvetydig projektidentitet bevarar redan kontraktsvaliderade cellrader. Projekt-/Zeus-budgetar blir okända och ingen egen cell gissas. Ett fel i själva cellkällan förblir ett fel. Negativa identitetsfall behålls och provar nu säker degradering i stället för avvisning av all cellinformation.

Periodkontrollen i O9 finns kvar. Den avsiktligt ändrade förväntningen visar gemensamt totaltak i stället för det historiska celltaket1500; det följer ägarens befintliga budgetbeslut och rättningen i detta uppdrag. Den gamla felaktiga visningen förbjuds uttryckligen i ett separat prov. Inget test tas bort.

Inga nycklar, budgetar, mandat, RLS-policyer eller produktionsdata ändras av #665. Migrations272 i #674 behåller egen Supabase-gren, rollback-torrkörning och zeus-drift-godkand. Drift är inte verifierad av detta dokument.
