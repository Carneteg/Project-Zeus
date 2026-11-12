# Cockpit A: läsprov och korrigerad auditdiagnos

2026-11-12, Codex intern utredning. Ägaruppdrag:
[#143/6810860046](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-6810860046).
Main vid läsningen: `9c2ea383547ea32c8b3d9c639b75ac77bb27bc70`.
Klientkandidat: `2bb9771f39313bae16c5ac3eaa17d7c58565ff00`.

## Vad som är byggt

Kandidaten filtrerar importerade projekt före idéernas radvalidering och
paginering. Ett trasigt vanligt idékort nekas fortfarande. Roadmap läser
plan, audit och arbetsläge var för sig: en felande källa döljer inte en läsbar
källa och blir inte en tom, frisk lista. Strikta kontrakt och projektnivåer
består. Detta är byggt och provat i klienten, inte infört i produktion.

På just `2bb9771`: 85 klientprov och 144 Python-tester passerade, liksom
Chromium mot byggd sida med isolerad Supabase-fixtur. Browserprovet prövar
importformen, det trasiga vanliga kortet samt nekad audit respektive nekad
plan. Inga produktionsanrop gjordes från det provet. Bygget är reproducerbart.
Källisoleringens regression föll före rättningen. Ingen oberoende
slutgranskning eller PR-kod-CI påstås; Vercels förhandsvisning är separat.

## Rättelse av den tidigare grundorsaken

[Pass49-kvittot](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-6811800152)
har korrigerats. Slutsatsen att auditens läsväg hade en belagd
behörighetskonflikt var felaktigt grundad på enbart heltabells-SELECT.
PostgreSQL kan ge SELECT på enskilda kolumner. Detta skyddsmönster finns
redan i migration 034 och uppmärksammas uttryckligen i 120.

Färsk katalogläsning den 12 november visar:

- `zeus_audit` och `zeus_secrets_oversikt` använder `security_invoker=true`.
- `authenticated` saknar heltabells-SELECT på `zeus_secrets`, men har SELECT
  på alla de metadatakolumner som översiktsvyn läser. Den skyddade kolumnen
  `vault_secret_id` är nekad och ingår inte i översiktsvyn.
- Rekursiv kontroll av vyberoenden hittar inga refererade kolumner utan
  SELECT. Alla nio publika funktioner som vyerna beror på får köras av rollen.
  RLS-policyernas refererade `is_admin()` får också köras.
- `authenticated` och `authenticator` har `statement_timeout=8s`.
  Det är konfiguration, inte bevis för att det aktuella felet är en timeout.
- 47/47 native-lästa auditrader följer det befintliga JSON-kontraktet,
  inklusive formatkontroll. Native-läsningen bevisar inte ägarens HTTP-väg.

Inga nyckelvärden lästes. Inga grants, RLS-regler, funktioner, vyer eller
sessionsidentiteter ändrades. Ingen ny metadataläsfunktion eller migration
behövs på grundval av den återtagna slutsatsen.

Kolumnrättigheten kan reproduceras med enbart katalogläsning:

```sql
select a.attname,
       has_table_privilege('authenticated', c.oid, 'SELECT') as table_select,
       has_column_privilege('authenticated', c.oid, a.attname, 'SELECT') as column_select
from pg_class c
join pg_attribute a on a.attrelid = c.oid
where c.oid = 'public.zeus_secrets'::regclass
  and a.attnum > 0 and not a.attisdropped
order by a.attnum;
```

## Faktisk HTTP-timeout verifierad i pass51

Befintliga Supabase-loggar lästes med `query_logs` för 11 november03:30 till
12 november03:30UTC. Bara metod, sökväg, roll, status och tidsmått valdes ur
API-loggen. Inga JWT, cookies, API-nycklar eller nya anrop användes.

| Tid UTC, 11 november | GET /rest/v1/zeus_audit |
| --- | --- |
| 17:33:49.520, requesttid | authenticated, HTTP500, `PostgREST; error=57014`, upstream8098ms |
| 23:22:38.212 | authenticated, HTTP200, upstream4388ms |
| 23:22:46.319 | authenticated, HTTP200, upstream5753ms |
| 23:23:01.407 | authenticated, HTTP200, upstream4429ms |

PostgREST14.5-loggen17:33:57.615, cirka8,1s efter requesttiden, visar
SQLSTATE57014 i kedjan
`zeus_manader_i_rad → zeus_manad_netto_totalt(24) → zeus_manad_netto`.
Det belägger ett avbrott i månadsmätningen och visar senare lyckade anrop.
Det bevisar inte att alla tidigare UI-fel hade samma orsak, vilken ägarsession
varje loggrad avsåg, eller en bestämd framtida svarstid. Inget
behörighetsbygge motiveras av den återtagna ACL-slutsatsen.

## Reproducerbart SELECT-förslag, inget införande

[Läsprovet](COCKPIT-A-PLAN-GRINDAR-LASPROV-2026-11-12.sql) beräknar
månadsmätningen en gång med MATERIALIZED och återanvänder den. Den befintliga
STABLE-dygnsmätningen återanvänds också en gång. Alla sju grindrader, trösklar,
kolumner och beräkningsregler bevaras. Det är enbart en SELECT-fråga:
ingen vy/funktion ersätts och inga åtkomsträttigheter ändras.

Tvåvägs EXCEPT ALL mot befintlig grindvy på aktuell native-läst population:
**7 före,7 efter,0 avvikande rader**.

| Native EXPLAIN ANALYZE | Rader | Exekvering ms | Shared hit blocks | Read / written |
| --- | ---: | ---: | ---: | ---: |
| Befintlig grindvy | 7 | 1252.988 | 132530 | 0 / 0 |
| Bara månadsmätning återanvänd | 7 | 782.672 | 83540 | 0 / 0 |
| Månad + STABLE-dygn återanvänd | 7 | 437.151 | 46714 | 0 / 0 |

En enda mätföljd med cache och native-behörigheter: ingen SLA, statistisk
benchmark eller ägar-HTTP-acceptans sluts av den. Hela befintliga auditfrågan
gav47rader på1454.741ms i ett separat nativeprov; dess grindgren tog1247.281ms.
Den fulla auditvyn har inte ersatts i något prov.

## Gränsfallsprov, pass52

[Provgeneratorn](../../tests/db/cockpit_grindar_lasprov.py) läser det faktiska
SELECT-förslaget och ersätter enbart indata med CTE-fixturer. Den skapar ingen
anslutning eller några databasobjekt. Genererad fråga använder bara VALUES,
CTE:er och PostgreSQL:s inbyggda funktioner, utan produktionsrelationer,
egendefinierade DB-funktioner, roller eller sessionsändringar.

Detta gäller den exakt granskade källan med SHA256
`ee9048b5c6f2b855c3faa001c94c78f4334b8878a52f7d28c03d26ec8a2a8a16`,
som generatorn nu kräver före omvandling. Textkontrollerna i sig är ingen
SQL-sandlåda: även en SELECT kan innehålla funktioner med sidoeffekter.
En ändrad källa kräver ny läsgranskning av både källa och genererad SQL innan
hashpinnen får ändras. Kontrollera även generatorn; en hashpinne ersätter
inte kodgranskning eller databasens skydd.

Kör bara den inspekterade fixturen i en isolerad testdatabas med en roll utan
superuser, BYPASSRLS, DDL-/skrivrättigheter eller åtkomst till produktionsdata.
Kör inom en uttrycklig READ ONLY-transaktion och avsluta med ROLLBACK.
READ ONLY ensamt stoppar inte alla sessionssidoeffekter; isolering och
minsta behörighet behövs också. Använd aldrig ägar-/produktionssessionen för
att köra SQL från en ändrad PR. Detta är ett krav på ett eventuellt framtida
omprov, ingen instruktion att skapa en ny provgren eller ändra roller här.

Faktiskt kört i PostgreSQL med fasta förväntade svar: **24/24 fall,
168/168 grindrader**. Fallen täcker tomt underlag,13/14/15dygn, verifierad/
overifierad/negativ intäkt, exakt tröskel och ett öre under5000/25000/50000/
75000, två/tre månader, senaste/mellersta avbrott, innevarande ofullständig
månad, fyraveckorsfönstrets båda kanter samt medelvärde vid/över/under300min.

Alla **6/6 mutationer fångades** av sina avsedda fall: strikt dygnsgräns,
strikt månadsgräns, ofullständig månad medräknad, overifierad intäkt
medräknad samt ändrad vänster/höger veckogräns. Åtta lokala negativa
kontroller nekar saknat/felaktigt kvitto, överlevande/felriktad mutation
och främmande eller extra SQL. Inga befintliga tester har tagits bort.

Det befintliga intäktsvillkoret är >0 trots visat krav1; provet med0,01
bevarar det uttryckligen. Provet ändrar ingen affärsregel. Detta är interna
semantikprov, inte negativa RLS-/ägarprov eller en installerad vy.

Återskapa frågan och kontrollera det verkliga JSON-svaret separat:

```sh
python3 tests/db/cockpit_grindar_lasprov.py --sql /tmp/cockpit-grindar.sql
# Kör enbart den genererade SELECT-frågan i PostgreSQL; spara svarets JSON-rader.
python3 tests/db/cockpit_grindar_lasprov.py --check-results /tmp/cockpit-grindar-result.json
```

Under samma molnyta: pass52-fixture-query.sql SHA256
`21a8dde26d18775f686bef758603990eec078231edd0500a3ac3d086baab6835`,
pass52-fixture-results.json SHA256
`1796a09292a657e091ca23db1138bc9f8db5eba0019522ad88c1539122893bd5`.
Förslagets bytes är oförändrade: SHA256
`ee9048b5c6f2b855c3faa001c94c78f4334b8878a52f7d28c03d26ec8a2a8a16`.

## Full native-auditparitet, pass52

Den aktuella auditdefinitionen lästes ur pg_get_viewdef. I en ren SELECT
skuggades bara dess grindkälla med förslaget som lokal MATERIALIZED-CTE;
ingen faktisk vy ersattes. Tvåvägs EXCEPT ALL över alla åtta kolumner gav
**47 före,47 efter,0 avvikande rader** i samma databasfråga/snapshot.

En separat negativ SELECT-variant utelämnade med avsikt den externa
samordningsrapporten i kandidatresultatet:47före,46efter,1avvikelse. Jämförelsen
fångar alltså en förlorad extern rad. Ingen extern rapport raderades eller
ändrades i databasen.

Före/efter-läsning bekräftade identisk auditdefinition,
MD5 `f421558ca5a974fbc684b4d54fbb487f`, ägare postgres, befintlig ACL och
`security_invoker=true`. Det är läs-/metadatabevis; ingen installation eller
återställning har körts. Rollen och RLS-vägen i ett faktiskt ägar-HTTP-anrop
är fortfarande separata acceptansprov.

Fullt fråge-/resultatunderlag: pass52-full-audit-evidence.json SHA256
`227bf83ca1632be6860e76a7d1d2784aef26cb6db3ebc58f07de53c4e7bc3f23`
under den befintliga molnytan.

Innan en faktisk grindvy ändras återstår C-lista/mandat och kvalitetsrisk,
negativa rättighets-/ägarprov, exakta
före-definitioner/ACL och återställning samt granskning och CI på sluthead.
Skyddade grindar kräver giltigt ägarbeslut och ordinarie driftflöde; detta
protokoll ger inget införande-ja. Ingen SQL-migration eller nummerserie
har skapats. Den tidigare8s-gränsen har inte höjts.

## Nattavbrottet är separat

Cron51723 den12nov02:15–02:17 avbröts efter120s i självtest261 genom
modellrankning/prisuppslag. Installerad nattkörare, MD5
`73347d9a394fb224628ca28965f41eab`, kör alla sviter alfabetiskt i ett
enda cronanrop. Stacken bevisar inte en svits hela körtid eller att den
innersta prisfunktionen ensam tog120s.

Ett rent prisvy-uppslag skannade30rader på1.756ms; det ersätter inte ett prov
av rankningen eller nattbatchen. Ingen natt-/självtestkörning eller modellstart
gjordes. Se även [279-batchprotokollet](279-PERFORMANCE-2026-11-10.md), som
uttryckligen inte påstår snabbare enskilda runtimeanrop.

## Kvar och ansvar

Codex äger fortsatt A:s säkra rättningsförslag, faktiska HTTP-/UI-acceptans,
PR och införandekvitto. Vid pass50 fyllde tre ordinarie PR:er taket
(#556/#740/#745); bot#748 var separat. A:s gren och klientfix bevarades.
B/C väntar efter A och Claudes D/E rörs inte.

## Aktuell klientleverans, pass54 06:34 UTC

Main `3174b060a0099dd1de978261858cf9de6af3cd48` är intagen. #740 och #749
är nu mergade; kvar vid köläsningen är två ordinarie PR:er (#556/#745) och
det automatiska driftkvittot #750. Klientförslaget ryms därför i en egen PR
utan att något annat arbete stängs.

Idéer och Mottaget filtrerar importer före kontraktsvalidering och paginering;
Portföljens importer bevaras. Roadmap isolerar nekad/felaktig audit respektive
plan och visar okänt för den oläsbara delen. Den gamla fasta roll-/frysmeningen
i Roadmap är ersatt med en beskrivning av den faktiska arbetslägessynken;
ingen historisk granskare utses i gränssnittet.

Detta förslag ändrar inga databasobjekt, åtkomsträttigheter, grindar eller
modellanslutningar. SELECT-provet ovan är fortsatt ett utredningsunderlag,
inte en installerad prestandarättning. Den kvarvarande audit-timeouten
behöver egna ägar-/negativa rättighetsprov och återställningsbevis före
eventuellt backendinförande. Klientens felisolering kan granskas separat.

Efter mainsynken passerade 85 klientprov, 144 Pythonprov och Chromiumresan
med simulerad Supabase. Dessa lokala källor omfattar ingen riktig ägarsession
eller produktionsacceptans. Efter ändringen av den fasta meningen passerade
åter 85 klientprov och Chromiumresan. Sluthead och CI redovisas på PR:en.

## Granskningsfynd rättade, pass55

Qodo6816665804:s Medium var reproducerbart: den gamla generatorn accepterade
`pg_catalog.set_config(...)` i den behållna SELECT-kroppen. Reproduktionen
genererade bara text och körde ingen SQL. Generatorn kräver nu det exakta
granskade källfingeravtrycket före omvandling, och instruktionen ovan kräver
inspektion, isolerad testdatabas, minsta behörighet och READ ONLY/ROLLBACK.
Det är inte ett påstående att textkontroller eller hashpinnen är en sandlåda.

Fem automatiska regressionsprov bevarar det granskade resultatet och nekar
ändrad semantik, extrasats och funktionsanrop för sessionsinställningar,
notifiering och advisory-lås. Nekad indata får inte skriva över en tidigare
inspekterad utdatafil. Proven föll före rättningen och är gröna efter den.
Källans SHA256 är fortsatt ee9048b5…a8a16 och genererad SQL är byteidentisk,
SHA256 21a8dde2…b6835; inga nya PostgreSQL-/RLS-/driftprov påstås.

Geminis Medium4547156059 är också rättat: vymockens `neq` finns nu och
filtrerar faktiskt rader, i stället för att bara vara en tom kedjemetod.
Ingen runtimekod ändras av dessa två provrättningar. Main82d163ca är intagen;
85 klientprov, 149 Pythonprov inklusive de fem nya samt Chromiumresan
passerar på de nya källorna. CI och slutgranskning måste gälla nya headet,
inte #751:s tidigare gröna dd2a2dc.

## Underlag i den befintliga molnmiljön

- `pass50-source-evidence.json`: SHA256
  `85232986aa4bc75e0b7662cb1b23644f687476a85d081fee9b4af7cf20f84fed`.
- `pass50-audit-native-rows.json`: SHA256
  `08146c65f7d8eb0ae4588ef87a237c0b136877f758f0b0245bfa6a19803a9427`.

Filerna finns under `/workspace/zeus-audit283-evidence/`. Källpaketet innehåller
de faktiska katalogresultaten och den rekursiva läsfrågan. Testloggar från
`pass49-*` gäller den ovan angivna klientkandidaten och återanvänds inte som
nya CI-/granskningskvitton. Chatt-, CI- och anslutningskostnad är okänd.

## Nytt underlag från pass51

Samordning:
[#143/6813558725](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-6813558725).

- `pass51-source-evidence.json`, SHA256
  `019d5e7c07c3a6ab0710da722baa049603e3db4da74196e76d471abd1e205bc2`.
- `pass51-plan-grindar-read-proposal-v2-clean.sql`, SHA256
  `ee9048b5c6f2b855c3faa001c94c78f4334b8878a52f7d28c03d26ec8a2a8a16`.

Båda finns i samma `/workspace/zeus-audit283-evidence/`. Källpaketet innehåller
faktiska API-/Postgres-loggutdrag, definitioner, planer och paritetssvar.
Inga nya Zeus-modellanrop eller reservationer gjordes; kostnad är okänd.
