# 310, andra granskningsrättningen

Tobias beställde ordningen: integration mot main,276-fel, projektkoppling
på händelser och verifierad frågeplan. Detta är nytt SQL-innehåll; gamla
nativebevis och det gamla hashbundna ja:t gäller endast tidigare bytes.

## 276: roten och rättningen

Oförändrat tests/db/granskare_valfri_276.sql reproducerade CI-felet lokalt:
en dubblerad aktiv byggkörning vid samma felköomtagning.310 flyttade epoken
även för bygguppdrag och ändrade därmed den historiska byggvägens timing.
Nu sker den tidiga epoken bara för kor_igen på TEXTLÄGE i Zeus arbetsyta.
Övriga uppdrag och avfärdanden behåller sin sena epok. Raden låses och
valideras fortfarande först. Samma276-prov ger28/28 gröna utan att provet
eller en historisk produktionsmigration har skrivits om.

## Händelser och index

Vyn hämtar projekt från byggordern (via körning eller händelsens byggorder),
uppdragets board_project_id eller projekt_id. UUID-värden kontrolleras före
konvertering; felaktiga värden och byggorder=true kraschar inte läsningen.
Zeus-händelser utan projekt behåller niva=zeus. Händelser från
zeus_moln_klar har separata fasta etiketter som inte hävdar att det avslutade
uppdraget ligger kvar i kön. Råa fel, mål och JSON-payloads visas aldrig.

Ett partiellt index agent_events_moln_begaran_310 stöder de tre händelsetyperna
med task_id och sortering på created_at desc. Install/rollback nekar ett
okänt eller ogiltigt index med samma namn. Rollback tar bort enbart detta
nya index och självtestet, återställer RPC/vy och behåller händelserna.
Ordinarie indexbygge har lokala lock_timeout=1s och statement_timeout=60s
under driftflödets transaktion. Ingen CONCURRENTLY-väg eller driftgenväg.

Frågeplanen gäller den riktiga invoker-vyn, rollen authenticated med
SQL-simulerade ägarclaims och utan tvingande plannerflaggor.200000 brus-
händelser och100 matchande rader: Seq Scan filtrerade200001 rader före;
Index Scan på det nya indexet filtrerade0 efter. Senaste lokala mätningen
är9,473ms före och1,351ms efter. Detta är ett syntetiskt lokalt mätprov,
inte en utlovad produktionstid. Planträden och återspelbart CLI finns i
query-plan.json och tests/db/725/recent_plan.py. Produktionsmetadata lästes
enbart: cirka9797levande rader och4202496byte heap den13nov17:26UTC.

## Prov och kvarvarande grindar

58/58 minimalprov,13 fullscenarier/92kontroller och ett utökat kanoniskt
självtest med12scenarier/89kontroller. Egna fall täcker starter_uteblir,
projekt-/byggorder-/körningskoppling, ogiltiga UUID:n, fasta feltexter och
ickeägaren. CI:s nya felko_textlage_310.sql kräver12/12 och89assertioner;
en mutation som flyttar tillbaka epoken ger2/12 och återställs efteråt.

Det första breda lokala försöket använde C-locale och föll i ett äldre
143-prov eftersom Ä inte omvandlades till ä. Ingen äldre kod ändrades;
klustret gjordes om med CI-imagens en_US.utf8. Hela selftest.sh avslutades
med exit0, inklusive nattprovens179sviter/1389kontroller. De tre separata
samtidighetsproven (099, lärandebudget och global budget) kördes därefter
seriellt med exit0. Efter integration av main307 verifierades dess6/6,
rollback och omkörning, därefter310:s12/12 med89kontroller och232riktade
Pythonprov. sh -n godkänner den integrerade testkedjan.

Ett extra nattprovsförsök efter hela aktiveringskedjan var inte ett giltigt
slutprov: dess gamla förvillkor var redan ändrade. Det kördes dessutom först
parallellt med099 och gav en fixture-deadlock. Inget av dessa försök räknas
som godkänt bevis. Det ordinarie fullprovet ovan körde rätt ordning och gav0.

Historiskt läge 13 november: managed-Supabase-omprov var ännu inte gjort: create_branch fastnade i
verktygets kostnadsdialog, som avbröts utan skapad resurs. Ett dokumenterat
confirm_cost_id avvisades av servern som unrecognized_keys. Återläst
branchlista visar bara main. Inga nya produktionsskrivningar eller betalda
modellprov har utförts. Tidigare native-proof-current.json avser första
hashen6ddbd217 och får inte tillskrivas denna revision.

Gammalt villkorat310-ja har flyttats till ersatta_godkannanden i DRIFT_JA,
med originalcitat/hashar bevarade. Det gör inte nya SQL:en driftberättigad.
Efter native-omprov behövs faktisk ny Claude-läsning, exakt grön CI och
nytt hashbundet Tobias-ja innan merge och ordinarie driftflöde.

## Nytt nativeprov genomfört 14 november 2026

Tobias godkände uttryckligen det länkade beroendepaketet, en ny datalös
provkopia, #725-provet och borttagning efteråt, inom det befintliga taket
50 kr. SQL på `6b1525a930ed3f89daca965abe4c67b860c89496` är oförändrad:
SHA256 `2e37395a84fcc0758e07cb3df74650785748bd2e49c4b2ebb3795a9746d9f690`;
rollback `a462831d0e4b3c551bf0ba2c6dd2ac1f6c9f5628d4f15d81d4a04af3e96b31ac`.
Råa verktygskvitton, manifest och fingeravtryck finns i
[native-20261114.json](native-20261114.json).

Den egna kopian `codex-725-approved-20261114` skapades 07:02 UTC,
projekt `epblhczdtmnxthlovshx`. Supabases historiska replay stannade på
förväntad 217-bas, 211 ledgerposter. Recovery683, manifestets 68 filer
och den tidigare dokumenterade fyrgrantsadaptern återspelades bara där.
Filhasharna kontrollerades före återspelning. Cron stängdes av och extern
dispatch hölls avstängd. Produktionsprojektet ändrades aldrig.

| Prov | Resultat |
|---|---|
| Kandidat och acceptansprov i ROLLBACK-torrkörning | 12/12, 89 assertioner |
| Installation på kopian, två acceptanskörningar | 12/12 och 89 assertioner i vardera |
| Tabell-/katalogfingeravtryck över dubbelprovet | Samtliga 211 publika tabeller, RPC och vy oförändrade |
| Sen felköepok återinförd som rollbackmutation | 2/12; tio fel fångade, mutation återställd |
| Ominstallation efter tillförda PUBLIC-/authenticator-grants på självtestet | 12/12; självtestets ACL åter bara postgres, SECURITY INVOKER |
| Oförändrad 276-regression efter installation | 12/12 scenarier |
| Explicit rollback efter COMMIT | Ursprunglig RPC/vy, ACL, ägare och options återställda; självtest och index borta |
| Säkerhetsadvisors före/efter installation | Identiska fynd när observationstid räknas bort: 19 INFO, 147 WARN |
| Aktivitet vid avslut | 0 uppdrag, 0 modelloggrader, 0 molnkörningar, 0 aktiva cronjobb |
| Borttagning | success=true; återläst grenlista visar bara main |

Explicit install/rollback lämnar avsiktliga revisionsspår: fingeravtrycken
ändras i `zeus_ddl_logg`, `zeus_arende` och `zeus_sjalvandring`. Ärendena
är DDL-vaktens incidenter och självändringarna har typen `arende`.
De övriga 208 tabellfingeravtrycken är lika före installation och efter
rollback. Full global dataparitet över installation/rollback påstås inte.
Det gröna dubbelprovets fulla 211-tabellsparitet är ett separat bevis.
Sekvensvärden omfattas inte av rollbackparitet.

Ett extra ominstallationsförsök efter explicit rollback avvisades av
automatisk godkännandekontroll: SQL-anropet saknade en in-query-grind som
bevisade den datalösa destinationen. Det försöket utfördes inte och räknas
inte som provbevis. Den redan genomförda ominstallationen ovan är separat.
Kopian togs därefter bort utan omväg.

Detta är en rekonstruerad nativebas, inte full produktionsparitet eller
HTTP-/webbläsarbevis för en verklig ägarinloggning. Manifestet utelämnar
271 enligt sitt deklarerade historiska förvillkorsfel; 307/308/309 finns
inte heller i det godkända manifestet. Tidigare lokal 307-kompatibilitet
är därför fortsatt lokal. Advisors är en jämförelse, ingen generell
friskförklaring; befintliga fynd består. Faktisk Supabase-fakturering och
chatt-/CI-kostnad är okända; ingen modell anropades.

Codex lämnar intern verifiering, inget eget slut-ACK. Kvar före merge och
ordinarie drift: faktisk Claude-läsning av slutversionen, grön CI på den
versionen och nytt hashbundet Tobias-ja för ovanstående SQL. Godkännandet
i denna chatt gäller provpaketet och borttagningen, inte produktion.
