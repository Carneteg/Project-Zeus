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

Nytt managed-Supabase-omprov är ännu inte gjort: create_branch fastnar i
verktygets kostnadsdialog, som avbröts utan skapad resurs. Ett dokumenterat
confirm_cost_id avvisades av servern som unrecognized_keys. Återläst
branchlista visar bara main. Inga nya produktionsskrivningar eller betalda
modellprov har utförts. Tidigare native-proof-current.json avser första
hashen6ddbd217 och får inte tillskrivas denna revision.

Gammalt villkorat310-ja har flyttats till ersatta_godkannanden i DRIFT_JA,
med originalcitat/hashar bevarade. Det gör inte nya SQL:en driftberättigad.
Efter native-omprov behövs faktisk ny Claude-läsning, exakt grön CI och
nytt hashbundet Tobias-ja innan merge och ordinarie driftflöde.
