# Nattkedjans isolering – kandidat 15 november 2026

Veckopunkt 4, direkt beställt av Tobias: ”då kör vi på din rekommendation”.
Byggare och intern verifierare: Codex. Detta är ett onumrerat granskningspaket,
inte en installerad migration, slutgranskning eller ett införande-ja.
Skrivclaim: [#143/6892024513](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-6892024513).

## Felet och den ändrade körvägen

Cronjobb 3 kör i dag `select public.zeus_kor_sjalvtester_natt()`.
Run 68269 den 15 november avbröts efter 120 sekunder. Alla sviter delar
den satsens tidsgräns och transaktion; timeout rullar tillbaka loggarna.
Den senaste sparade hela produktionsnatten var fortfarande 10 november vid
den läsningen. En definition i katalogen bevisar inget genomfört test.

`runner.sql` använder samma anslutning men flera toppnivåsatser i crons
SQL-kommando. Varje svit anropas i en egen BEGIN/COMMIT, med 120 sekunder
per sats. Sviteffekter rullas alltid tillbaka i ett inre undantagsblock;
resultatet skrivs därefter och committas före nästa svit. `query_canceled`
hanteras uttryckligen. Misslyckade assertioner, tomma sviter, undantag och
timeout får aldrig ge grönt. Den sista satsen ger cron ett fel om passet
inte är helt godkänt, efter att resultaten har sparats.

Det finns en passbudget på 30 minuter. Ingen ny svit startas när dess
hela 120-sekundersbudget inte ryms. Ett watchdog-stopp lämnar återstående
sviter okörda och passet rött. Detta är en spärr före nästa svit, inte en
extern process som kan döda en förlorad anslutning. Varje SQL-sats har sin
timer och låsväntan begränsas till 5 sekunder. Ett avbrutet backendpass
förblir ofärdigt och markeras `interrupted` när nästa låsta pass startar;
tidigare resultat bevaras. Ett ofärdigt pass är aldrig en färdig leverans.

Katalogen inventeras vid varje start. OID, funktionsdefinition, ägare och
ACL binds till passet och kontrolleras före anrop och vid avslut. Det fasta
cronkommandot innehåller 512 stegplatser; över 512 sviter stoppar starten
uttryckligen. Inga sviter kapas tyst. Argumentkrävande hjälpfunktioner körs
inte. Samtidiga starter nekas med ett sessionslås.

Produktionsläsningen visade PG17.6 och `cron.use_background_workers=off`.
Kandidaten kräver denna libpq-väg; bakgrundsarbetarläge nekas. Lokal
verifiering använder ett enda simple-query-meddelande, precis som denna
anslutningsväg, inte en klient som skickar varje rad separat.

## Underhåll och inställningsloggen

Runnern skriver aldrig molnflaggan, aktiverar ingen worker och återställer
inte ett äldre ägarvärde över en senare ändring.

- 226:s befintliga spärr för paus, noll aktiva körningar och lås bevaras.
  Ett uteblivet underhållsfönster ger `blocked_context`, inte 36 gröna fall.
- 299 kör sina två riktiga läsassertioner mot faktiskt molnläge. Under
  ägarens paus blir resultatet 0/2 och `blocked_context`. Ett separat
  aktiveringsprov görs först när ägaren faktiskt har aktiverat molnet genom
  befintlig väg. Ingen grön helhetsnatt påstås under denna paus.
- `settings.sql` rättar bara de två valen av testets inställningsloggrad:
  transaktion, exakt inställningsnyckel, UPDATE och ett sekvensmärke taget
  före testets egen ändring. Äldre loggrader, även för samma nyckel, kan
  inte väljas. Alla 19 testnamn och assertioner bevaras. Föreversion,
  ägare, ACL och funktionsmetadata kontrolleras; rollback finns separat.

Rankning, tokenberäkning, budgetar, runtimegrindar och 226/299:s
testdefinitioner ändras inte. Prestandaförslagen från felsökningen ligger
kvar som separata diagnostiska förslag och används inte i denna kandidat.

## Filer och återställning

| Fil | Syfte |
|---|---|
| `runner.sql` | Privat schema, pass/resultat och invokerfunktioner, utan API-grants |
| `settings.sql` | Versionsvaktad framåträttning av loggradens identitet |
| `settings-rollback.sql` | Återger den exakta gamla testkroppen och bevarar metadata |
| `cutover.sql` | Byter bara kommandot på ett verifierat befintligt cronjobb |
| `rollback.sql` | Återger bara vårt eget exakta cronkommando; sparar historiken |
| `real_suite_probe.py` | Återskapar main och kör alla riktiga lokala sviter |
| `native-test-fixture.json` | Fyra tidigare lästa katalogskillnader, endast lokal rekonstruktion |
| `volume-fixture.sql` | 3 988 syntetiska loggrader genom ordinarie loggvakter |
| `native-catalog.json` | Daterade funktionshashar och metadata, inga produktionsrader |

Återställningsordning: verifiera att cronjobbet inte kör, återställ dess
kommando med `rollback.sql`, återställ testet med `settings-rollback.sql`.
Okänd/ändrad jobbrad nekas. Jobbets id, schema, aktivering och köridentitet
bevaras vid både byte och återställning. Inga andra jobb ändras. Det privata
schemats bevis och gamla `zeus_selftest_logg` raderas inte.
Den bevarade gamla nattfunktionens body-MD5 måste fortfarande vara
`73347d9a394fb224628ca28965f41eab` vid både byte och återställning;
en senare ändrad funktion aktiveras aldrig genom en blind rollback.

## Reproduktion och bevisgräns

Källbas: `b64299ad807924105243b492969b6fe8cb251ea6`. Dockerbild:
`postgres:17.6-alpine`, observerad digest
`sha256:ef257d85f76e48da1c64832459b59fcaba1a4dac97bf5d7450c77753542eee94`.
Alla provcontainrar använder `--network none`, inga portar eller nycklar.

```sh
python3 tests/db/nightly_isolation_probe.py
python3 docs/reviews/nightly-isolation-2026-11-15/real_suite_probe.py
```

Första kommandot provar timeout/fortsättning, rollback av sviteffekter,
committade delresultat efter ett yttre fel, watchdog, samtidighet,
katalog-/ACL-byte, stängda API-roller och cronbyte/rollback. Andra kommandot
återskapar migrationsbasen med samma Supabase-stubbar som CI. PostgreSQL:s
JIT är av; CI:s fsync-/synchronous_commit-/full_page_writes-inställningar
är av. Det är inte produktionshårdvara eller full Supabase-paritet.
3 988 matchar loggantalet, inte datans verkliga fördelning. Lokalt finns
0 uppdrag, 0 byggordrar och 1 projekt, mot tidigare native 539/27/4.

Den äldre katalogen hade 183 sviter. Main har därefter fått 318:s nya
svit: helhetsprovet ska köra alla 184. Inga tidigare sviter tas bort.
Körningsresultat och hashar sammanställs efter avslutat prov i
`verification.json`; enbart grön regressionsharness är ingen grön natt.

Första fullprovet slutfördes 15 november 09:17 UTC (10:17 svensk tid):
alla 184 sviter fick separata sparade kvitton på 487,768 sekunder, utan
timeout. Längsta sviten var 226 på 48,137 sekunder. 183/184 sviter och
1434/1436 fall var gröna. Utfallet är avsiktligt **inte** en grön helhetsnatt:

| Grupp | Faktiskt lokalt resultat |
|---|---|
| Övriga 182 sviter | 1398/1398 fall |
| Underhåll 226 | 36/36, verifierad pausad och stilla lokal miljö |
| Aktivering 299 | 0/2, `blocked_context`, molnet fortsatt av |

De två felande aktiveringsassertionerna kördes; de togs inte bort eller
gjordes gröna för att få en bättre totalsiffra. Ett operativt pass med molnet
på kan i stället blockeras av 226:s underhållsspärr. Dessa två kontexter
kan inte ge ett samtidigt produktionskvitto; deras verkliga separata prov
ska framgå i rapporteringen. Kandidaten bevarar detta hinder och lämnar
hela passet rött när någon kontext saknas.

Inställningstestets före/efterprov var rött på den gamla källan och 19/19
med kandidaten trots tidigare loggrader för både en annan och samma nyckel.
Idempotens och exakt rollback passerade. Produktionsläsning 09:18 UTC
visade fortfarande gamla nattfunktionen, cronjobb 3, run 68269 `failed`,
183 definitioner och senaste helhetsloggen 10 november. Inget införande
eller lyckad produktionsnatt följer av det lokala resultatet.

Det fristående paketprovet från en ren rekonstruktion slutfördes 09:30 UTC:
527,230 sekunder, samma 184 körda och sparade resultat, inga timeouter och
samma enda kontexthinder. Samtliga 35 regressionskontroller är gröna.

## Återstår före drift

PR-taket hindrar en ny PR. Grenen bevaras med kandidat och prov; Codex
äger köpost och fortsatt beredning. Detta paket ändrar inga scheman i drift.

När det finns plats: verifiera aktuell main/katalog, paketera en numrerad
framåtmigration och dess verkliga drift-efterprov, integrera provet i CI,
och låt Claude kvalitetsgranska exakt slutversion. Native Supabase/pg_cron
måste provas med faktisk körningslogg, avbrott och rollback. Inget avbrutet
Supabase-kostnadsförsök återstartas genom paketet. Cron-/driftändringen
kräver ett konkret hashbundet ägarbeslut och befintligt driftflöde, först
efter dessa bevis. Kontrollera en faktisk ny natt efter införandet och
redovisa underhålls- och aktiveringsresultat separat.

Slutläsning 09:32 UTC: produktionen har nu 184 definitioner efter ett annat
arbetsspårs 318-införande. Cronjobb 3 och nattfunktionens gamla hash är
oförändrade; natt 68269 är fortsatt failed och senaste helhetslogg är 10 november.
Main 91fde006 ändrar DRIFT_JA och två testfiler mot den provade basen;
runnern, inställningstestets föreversion och övrig runtime-SQL är oförändrade.
Öppna PR: sju vanliga samt två automatiska kvitton 794/830, fortfarande
över taket. Detta kandidatpaket har ingen PR eller fyra kodjobb i CI;
Vercel Preview Comments på första publicerade versionen är inget sådant CI-bevis.
