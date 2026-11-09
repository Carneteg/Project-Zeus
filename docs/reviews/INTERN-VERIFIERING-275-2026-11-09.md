# Intern verifiering med bevarad kravbindning

Säkerhetsfortsättning på ägarbeslut #681 och PR #682. Codex/root integrerar; Codex-underagenten db_gate_inventory skriver endast migration275 och dess SQL-prov. Ingen annan modellleverantör har arbetat i denna fortsättning. Ingen produktion eller testgren har skrivits härifrån.

## Problemet och den byggda ersättningen

De äldre leveransfunktionerna binder ett gransknings-id till uppdrag, commit och låsta krav. Att ta bort id:t eller sätta en godkänd flagga utan verifiering skulle försvaga leveranskontrollen.275 behåller samma främmande nycklar och skiljer i stället uttryckligen mellan ett verkligt AI-utlåtande och intern deterministisk verifiering.

| Egenskap | Intern verifiering |
|---|---|
| Metod | `verifieringssatt=intern`, version `681-intern-v1` |
| Modelluppgifter | NULL; inga påhittade leverantörer eller modeller |
| Oberoende | Alltid false |
| Uppdrag | Rätt aktiva worker-claim, running-status och giltigt mandat/godkännande läses under radlås |
| Kod och krav | Full SHA, exakt kravversion/hash och faktisk ändrad filslista |
| Acceptans | Alla beslutade kriterier, inklusive obligatoriska ärvda fynd, mappas till faktiskt körda gröna prov |
| Återanrop | Samma kanoniska bevis ger samma kvitto; annan kod/claim/krav/bevis får inte skriva om utfallet |
| Historik | Befintliga negativa poster ändras aldrig; en riktig rättningsuppgift bevarar och prövar ärvda fynd |
| Behörighet | Nya RPC:er endast för betrodd exekverare, ingen ny browser-/modellåtkomst |

`cloud/intern_verifiering.py` validerar producentkontraktet före anropet; databasen validerar igen mot verkligt aktuellt uppdrag. Workern har en explicit adapter till sin befintliga leveranscallback. Adaptern köper ingen AI-granskning och har inget modellalternativ som tyst reserv. Dess provkörare injiceras av betrodd exekverarkod, inte av en modelltext. Verkliga prov och deras mappning krävs; generellt gröna tester bevisar inte automatiskt godtyckliga naturliga språkkrav.

Diffen läses med `--no-renames`: båda sidor av ett filnamnsbyte ingår. Manifestet måste ange exakt samma filslista. Skyddade kärnfiler, projektskydd och kritisk risk kan inte sänkas till vanlig intern standardverifiering. Verifierade tillägg upphöjs inte utan separat tilläggsproveniens; grundkontraktet kräver därför tom tilläggslista.

## Prov och bevisnivå

Lokalt:224 riktade Pythonprov OK med4befintliga skips;70 kvalitetsprov OK även med enbart standardbibliotek. Nya prov täcker saknat kriterium, fel testreferens, rött/okört/falskt bool-resultat, fel task/SHA/kravversion/hash, fel riskklass, saknad provkörare, ändrad claim, skyddade filer och dolda filnamnsbyten. Den verkliga workerleveransfunktionen har provats via en attrappdatabas och en explicit intern callback; detta är ett integrationsprov, inte en produktionsleverans.

SQL-proven körs av `tests/db/selftest.sh`: registrering med realistiska syntetiska uppdrag, upprepade självtester, full återställning av testdata, immutable gamla utfall, riktig rättningsuppgift, ACL och återinstallation. GitHub CI-resultat binds till PR:ens exakta nya commit och redovisas separat i #681; tidigare gröna jobb flyttas inte till ny kod.

## Införandegräns och kvarstående M3

275 är en kandidat och står `ej_i_drift`. Den ger en provbar intern väg med bevarade leveransbindningar. Den växlar ännu inte automatiskt om alla workers eller projektbyggare: en betrodd källa för verifieringsplan och provresultat måste vara ansluten först. Kritiska ändringars verkliga isolerings-/rollback-/ägarkvitton får inte ersättas med syntetiska prov eller en boolean från en modell. Kritisk positiv intern registrering är därför fortsatt stängd i denna grundversion.

Modellval/stoppvakt före bygge har ytterligare AI-granskarberoenden. Kandidat276 skiljer dessa från den slutliga verifieringen, med bevarad byggarbehörighet, budget, paus, mandat och försöksgräns. Dess provkvitto redovisas separat. Ingen leverans blir godkänd bara för att byggstart tillåts. Hela M3 räknas inte som klart innan dessa delar och automatkopplingen är testade.

Det separata Supabase-provet stoppades före274 av historiskt schemafel218 (SQLSTATE42P16), registrerat i [#683](https://github.com/Carneteg/Project-Zeus/issues/683). Dess engångsgren är borttagen och frånvaron återläst enligt #681/6735555781. Detta pass har inte skrivit i den grenen eller i273-grenen. Isolering och rollback är fortfarande overifierade; inget grönt kritiskt kvitto får skapas. Ett framtida grenprov måste redovisa exakt kod-/filhash, verkliga prov och före-/efterhashar för rollback.

## Återställning

Före drift: revertera kandidatens kod via PR. Efter eventuell godkänd drift: stäng intern aktivering först och använd en separat testad återställningsmigration som återställer föregående läsfunktion och spärrar nya registreringar. Radera aldrig historiska interna eller AI-kvitton för att få tillbaka ett gammalt NOT NULL-villkor; data och deras verkliga metod måste bevaras. Ordinarie Supabase-gren-, rollback-, ägar- och driftgrindar består.

Kostnad för chatt/CI är okänd. Inga nya Zeus-modellreservationer eller betalda modellprov startades.
