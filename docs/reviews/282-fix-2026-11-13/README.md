# 282: platstaksfixtur och namngivna fall i driftprovet

Tobias beställde rättning av den mergade men ännu oinstallerade 282 från
#703, samt namn på fallande fall i installationsloggen. Codex bygger på
main b67e63b. Detta är en ny kandidat, inget installationskvitto.

## Bekräftat fel

Driftkörning [43383357486](https://github.com/Carneteg/Project-Zeus/actions/runs/43383357486),
jobb131746092314, gav21/22 och stoppade före apply. SELECT07:41:40UTC visade
att282 saknas i ledgern och delegaten har ursprunglig MD5
05081b5aae45202c43ff95ab0ca5caed. Underlaget bekräftades:3aktiva projekt,
2ejZeus med budgetar500/3000, totaltak5000, startplatser8 och molnet på.
Se native-observation.json, som bara innehåller avgränsad läsning.

Samma kombination i lokal full migrationsåterspelning gav exakt:

> platstaket är8: alla får plats, ett nionde nekas — taket är8 med9aktiva projekt.

Självtestet hade då lagt till sex egna projekt. Platstaksprovet nådde sin
första kontroll med9aktiva, innan det ens prövade att fylla till8.
Den tidigare budgeträttningen i282 fungerar; den isolerade inte detta
separata platstaksfall. before.log visar den nya regressionen röd på den
tidigare 282-kroppen.

## Rättning

282 ändrar fortfarande bara den privata 237-delegaten. Precis före fall20
pausas dess namngivna provprojekt pm/pz/pa/p1/p2/pd **om de skapats i den
pågående transaktionen**. Äldre/verkliga projekt och runtime-spärren rörs
inte. Åtta-/nio-kontrollen och alla22testnamn/assertioner behålls.
Hela självtestets befintliga rollbackblock återställer också provprojekten.

Installationen känner igen både ursprunglig källa och tidigare282-tillägg,
vägrar okända eller felplacerade tillägg och är idempotent. Rollback tar
bort båda282-tilläggen och kräver exakt ursprunglig kroppshash. Wrapper,
importfunktion, owner/ACL/search_path och verklig produktionsbudget ändras
inte. Ingen gammal installerad282 skrivs om: den finns ännu inte i drift.

## Felutskrift

scripts/zeus_drift_godkand.py räknar och samlar fallnamn i **samma** anrop
av varje självtest. Bara fall där ok inte är true tas med; detaljfält och
godtycklig API-feltext skrivs inte ut. Fallnamn transporteras som begränsade
hextoken så att en testtext inte kan förfalska nonce/raise-markören.
Parsern avkodar dem, maskar kända nyckelformat/långa token och tar bort
kontrolltecken. Namn begränsas till160tecken; utskriften begränsas till
SVAR_MAX och markeras avkortad när den blir längre. Räkneverk, obligatoriskt
slut-raise, transaktionsvakt och godkännandekriterier är oförändrade.

Den nya parsern provades mot det verkliga gamla21/22-fallet i en lokal
rollback-transaktion. Resultatet i diagnostics.json är:

> zeus_selftest_projektimport_23721/22 … fall: "platstaket är8: alla får plats, ett nionde nekas"

Ett separat SQL-prov med en räknarsekvens verifierade exakt en utvärdering,
rollback av provfunktionen och att det fria detaljfältets nyckelattrapp inte
hamnar i loggen. Se single-evaluation.json. Positiva och negativa nonce-,
masknings- och parserprov finns i tests/test_zeus_drift_godkand.py.

## Verifiering

- Lokal PostgreSQL17.6 med Supabase-stubbar:280migrationer återspelade,
  inklusive CI:s uppskjutna ordning; local-replay.json anger filerna.
- 14normala population/session-kombinationer gav22/22 **två gånger**:
  budget0/2000/3000/5000, pausad/självmarkerad och den nya driftpopulationen,
  var och en i postgres respektive authenticator.
- Gamla budgetfixturen gav exakt0/22; borttagen budgetsummaspärr exakt
  budgetfallet rött (21/22); borttagen platsspärr exakt nionde-projekt-fallet
  rött (21/22). Varje negativ variant kördes två gånger i båda sessionerna.
  Totalt40svitkörningar med22bevarade fall, inklusive avsedda negativa utfall.
- Dataparitet i public/vault, inställningar och sessionsegenskaper efter
  varje självtest. Katalogprov: bara delegatkroppen ändrad; oförändrad
  wrapper/ACL/owner/search_path, idempotens och exakt rollback.
- 140riktade Python-/dokumentprov gröna. Shellsyntax, Pythonkompilering och diffkontroll
  passerade. Loggar och hashbunden sammanfattning är incheckade här.

Första matrixstarten pekade på fel lokalt databasnamn och gav inga prov;
det korrigerades till den uttryckliga kastbara zeus_selftest282. De första
Pythonproven stoppades av282:s gamla godkännandepost, vilket bekräftade
hashgrinden. Den utgångna posten togs bort; inget nytt ja skapades.

Proven använder riktiga SQL-funktioner men stubbar Supabase-tjänsterna.
authenticator är en lokal databassession, inte ett nytt HTTP-loginbevis.
Äldre nativekvitto för fc13ce37 gäller sin version och tillskrivs inte dessa
nya bytes. Nytt isolerat Supabase-/fullt införandeprov är ännu inte utfört.
Alla lokala kluster och nedladdade verktyg är borttagna. Ingen provgren,
produktionsskrivning, betald modellkörning eller kostnadsreservation skapades.

## Godkännande och nästa steg

summary.json innehåller exakta nya SQL-/rollback-/skripthashar. Den gamla
282-posten är borttagen ur DRIFT_JA.json eftersom dess SQL-hash inte gäller;
expired-approval.json bevarar den historiska posten. Inget nytt ägarja
har lagts in och282 går inte att välja för drift utan ett sådant beslut.

Även driftskriptet är C-listat och kräver ägarens ja före införande. Före
merge/installation återstår CI på exakt head, faktisk Claude-granskning,
tillämpligt isolerat nativeprov och ägarens nya beslut för de konkreta
ändringarna. Därefter gäller ordinarie driftflöde med torrkörning, efterprov,
advisors och kvitto. Codex äger beredningen; chatt-/CI-kostnad är okänd.

Main dee2d25:s 305-kvitto togs in via vanlig merge efter provningen; de
hashbundna SQL-/skript-/regressionskällorna är byteidentiska och140riktade
prov kördes gröna även efter sammanslagningen. En PR-plats var ledig vid
starten, men #785 öppnades under arbetet. Nu är #775/#778/#785 öppna.
Enligt [ROLLER](../../zeus/ROLLER.md) — "Högst 3 PR:er som agenter har
öppnat får vara öppna samtidigt" — öppnas ingen fjärde. Kandidaten pushas
på codex/282-fixture-diagnostics; PR/CI tas när en plats frigörs. Codex
äger den uppföljningen.

PR-taksblockeraren är nu hävd: #775 och #785 är mergade. Main13dc6de tas
in med vanlig merge; enda konflikten var LAGE, där båda daterade kvittona
bevaras. SQL-/skript-/regressionskällorna är byteidentiska mot provpaketet.
Kandidaten lämnas nu till PR-granskning och exakt-head CI; inga godkännanden
eller driftsteg följer av att en PR-plats har frigjorts.
