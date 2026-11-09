# Valfri AI-granskare före byggstart

Fortsättning på #681/#682, samordnad med #670. Codex/root äger integrationen. Codex-underagenten db_gate_inventory skrev endast276 och dess SQL-prov; samma leverantör OpenAI, ingen oberoende granskning påstås.

## Byggt

276 kopierar senaste gällande version av åtta runtimefunktioner och ändrar endast granskarberoendet före byggstart: manuellt/automatiskt modellval, byggarval, omval, förbedömning, stopporsak, start och operativ export. Ingen kandidat är inget AI-anrop. Äldre granskaruppgifter kan vara kvar som historik men exporteras NULL/NULL när modellen inte längre är valbar. Ett halvt modellpar är fortfarande ogiltigt. Byggarens valbarhet, giltigt ägarval, projektgräns, budget, nödstopp, återförsök, lås och behörighet kvarstår.

Python accepterar frånvarande granskare eller exakt SQL-NULL-par. Förbedömningens explicita NULL tömmer ett inaktuellt operativt val. Utan verifieringsbevis lämnas den redan byggda PR:ens order i `granskas`; inget anrop till godkännanderutiner eller merge sker. Detta är konkret verifieringsarbete, inte krav på att ansluta en AI. Körningen avslutar sitt byggförsök med texten att leveransen inte är verifierad. Försöksloggen anger `stoppad`, aldrig modellens `underkand` eller `godkand`. Saknad provmatning får inte skapa betalda rättningsordrar eller felaktigt påverka modellens kvalitetsandel.

Ingen ny worker, flagga, routing, modellbudget, nyckel eller produktionsmigration aktiveras.276 står `ej_i_drift`.

## Prov och säkerhetsomkontroll

Lokala projektbygg-/PR-prov:145 OK. De täcker normalflöde och röda tester, ingen AI/merge/godkännanderutin vid verifieringsgap, SQL-NULL-par, halvpar, uppdaterat förbedömningsval och separat försöksklassning. Övriga kvalitets-/worker-/mandatprov körs tillsammans och slutresultatet redovisas i #681.

SQL-kandidaten innehåller28 verkans-/regressionsfall:8modellval,8anropbarhet och12molnstartfall med verkliga syntetiska task/run/export-anrop. Dessa är ännu inte bevis för en riktig Supabase-gren. Historiska226/227/230-prov och mutationer behålls före276; nya acceptanser körs efter276 och i den riktiga nattkedjan.244:s OpenAI-stöd och201:s budgettestflagga bevaras i den nya självtestversionen.

275:s första CI fann en verklig PostgreSQL-inkompatibilitet: regexgränsen `{1,500}` överskrider motorns tillåtna repetitionsgräns. Den ersätts med teckenmask plus separat längdgräns, samma acceptans som Python. Det röda resultatet på fbfa988 används inte som godkänt databaskvitto. Nya275-prov körs dessutom tidigt så ett sådant fel stoppar före hela historikkedjan.

## Kvar och återställning

Full M3 är inte klart. Betrodd automatisk plan-/provmatning saknas fortfarande i projektens leveransväg.253:s separata mergekvitto har ytterligare AI-fält som behöver typad ersättning. Kritiska isolerings-/rollbackbevis saknas: separat prov blockerades före274 av schemafelet218, arbetsärende #683; engångsgrenen har städats bort. Inget saknat bevis sätts grönt och inget gammalt säkerhetsfynd försvinner.

Före drift återställs kandidaten via PR-revert. Efter eventuell framtida godkänd drift krävs separat testad framåtriktad återställning till exakta tidigare funktioner; historiska AI-/internkvitton får inte raderas. Ordinarie gren-, rollback-, ägar- och driftgrindar består. Ingen merge eller drift i detta pass. Chatt/CI-kostnad är okänd; inga nya Zeus-modellanrop eller reservationer.

## Extra säkerhetsfynd: äldre mergekvitto

Intern omkontroll fann att253:s befintliga kvitto kunde accepteras trots en motsägande aktuell rapport med röd CI, fynd eller fel squash/kvalitet.274:s motsägelsekontroll kräver nu också att den strikt validerade aktuella bedömningen är godkänd. Befintlig ägarväg och historiska kvitton utan aktuell rapport bevaras. Ett separat SQL-prov använder verkliga registrerings-/rapport-/vaktfunktioner,10positiva/negativa fall och en återställd mutation som tar bort just spärren. Ingen AI-ACK återinförs. Resultat på exakt sluthead redovisas i #681.
