# Provkörning av byggplaner

Tobias 2026-12-22, ordagrant: "Just att zeus stannar här igen, det måste vi kunna lösa tycker jag med simulering och
testning".

## Vad det är

Spärrarna runt ett projektbygge slår till en i taget, ofta först när en order redan har kostat pengar. Provkörningen
tar hela byggplanen och prövar varje del mot spärrarna på en gång, innan något byggs. Resultatet är en samlad lista.

Verktyget **rapporterar bara**. Det är ingen spärr, skriver inget i G0 eller i projektrepot och gör inga modellanrop.
Avslutskoden är 0 även när listan innehåller stopp. Att göra provkörningen till ett fast steg i kedjan är ny styrning
och kräver Tobias undantag från frysningen.

## Köra

1. Skriv ut SELECT-satsen: `python3 -m scripts.provkor_plan --sql-plan <plan-id>`. För ett planförslag, även ett som
   databasen nekade: `--sql-uppdrag <uppdrag-id>`.
2. Kör den mot G0 och spara svaret som JSON **utanför repot**. Underlaget innehåller projektets plan, och det här
   repot är publikt.
3. Hämta projektrepots main och kör
   `python3 -m scripts.provkor_plan --underlag u.json --repo <projektrepo> [--klara 1,2] [--json ut.json]`.

`--klara` anger vilka delar som redan ligger i projektrepot. Utan flaggan används de som G0 redovisar som klara.
Kravproven kräver `node`. K1 kräver Python-paketet `playwright==1.55.0` och `google-chrome`; saknas de står det i
rapporten att K1 inte är prövad.

## Vad som prövas

| Källa | Hur |
|---|---|
| Planspärren (356), otillåtna sökvägar, byggbarhet (436), flöden (437) | Databasens egna funktioner i SELECT, plus planens form för alla delar på en gång |
| Källkontrollen | Databasen för en sparad plan, repots filer för ett förslag |
| Låsta kravprov (435, 474) | Körs på riktigt mot projektrepot och bedöms med kedjans egen regel. Alla underkända kontroller visas, med vilken fil de läser, och prov som läser en saknad fil utanför delen |
| K1 (`scripts/publiceringsgrind.py`) | Körs på riktigt mot projektrepot |
| K1 för sidor som delen skapar | Ingen sida finns att pröva än. Bara avsändaren prövas, mot delens text: förbjuder delen den är det stopp |
| Ägaruppgifter | Företagsnamn, adress och kontaktväg som en del ska visa men som saknas i ordern och repot |
| Underlag i ordern | Betallänk eller commit-SHA som ordern säger att den bär men som saknas |
| Publicering | Filer som `.vercelignore` utesluter, och adresser utan filändelse när `cleanUrls` saknas |
| Kravtäckning | Krav i produktförslaget som inte finns i någon del. Nivån är slut, men en sådan plan godkänns inte heller automatiskt |

| Nivå | Betydelse |
|---|---|
| stopp | En spärr eller byggaren säger nej |
| slut | Delen kan byggas, men projektet blir inte klart eller sidan fungerar inte |
| risk | Har stoppat förut, eller går inte att avgöra i förväg |
| info | Bör vara känt |

K1-fel som redan finns på sidan är stopp bara för en del som inte får ändra någon sida. Andra delar får en risk, eftersom
byggaren kan rätta felet.

## Förkontrollen i molnbygget

Sedan steg 3 i lärandeplanen (ägarbeslutet i Zeus-private #66) kör molnbygget samma regler på varje ny byggorder i
projektvägen, innan någon modell anropas (`cloud/forkontroll.py`). Den **rapporterar bara**: ett stopp eller ett fel i kontrollen ändrar varken
ordern eller bygget. Kontrollen tar normalt några sekunder, avbryts efter 60 och gör inga modellanrop.
Den körs i en egen process utan nycklar. Planspärren och kravproven ingår inte, eftersom kedjan redan prövar dem.

Fynden sparas som händelsen `forkontroll` på orderns uppdrag i `agent_events`. Jobbloggen är publik och visar bara antal.
Jämför dem med hur ordern gick:

```sql
select o.status, (e.data ->> 'stopp')::int > 0 as stoppfynd, count(*)
  from agent_events e join zeus_byggorder o on o.id = (e.data ->> 'order')::uuid
 where e.event_type = 'forkontroll' group by 1, 2;
```

Att lämna tillbaka en omöjlig order till planeraren, och att föreslå en ny fast kontroll när ett fel upprepas, är inte byggt. Det
kräver en migration, och först ska rapporten visa att inga godkända ordrar hade stoppats.

## Mätning mot avgjorda ordrar

`scripts/provkor_historik.py` provkör varje gammal order mot repot som det var då ordern skapades. Mätningen 2027-01-01
stoppade **ingen godkänd order** och fångade ungefär en femtedel av de misslyckade (talen står i byggplanen i
Zeus-private #66). Före rättningarna samma dag stoppade verktyget även godkända ordrar. Reglerna är justerade efter samma ordrar, så talen visar att reglerna passar
historiken, inte hur de träffar på nya planer. De flesta misslyckade gäller kodens kvalitet eller drift och går inte att
se i beställningen.

## Vad den inte ser

- Kod som inte är skriven än. Provkörningen vet vilka filer en del får ändra, inte om ändringen blir bra. K1:s övriga
  krav på en ny sida (metadata, delningsbild, storlek på länkar) syns därför först när den är byggd.
- Kravprov som ännu inte finns. De skrivs när ordern byggs, så bara redan låsta prov kan köras.
- Tillfälliga fel: modellanrop, GitHub, Vercel, tak och kö.
- Reglerna för ägaruppgifter, avsändare och saknad kod letar efter ord i planen. De kan missa en annan formulering eller larma i onödan.
- Kostnadsramar: förslagets ram (433) och budgeten när planen läggs in prövas inte.
- Kravprov som 441 har låst upp efter två stopp i samma del stoppar inte i kedjan, men kan stå som stopp här.
- K1:s tålda fel räknas mot repots main, inte mot den publika sidan.
- Projektets sparade betallänkar läses inte ur databasen, så en egen betallänk på sidan står som stopp här men inte i kedjan.
- Ett kravprov som skriver filer eller läser utanför repot nekas här men inte alltid i kedjan. Det syns då som rött.
- Ett kravprov som själv fångar fel (`try`, `assert.throws`) ger bara risk, eftersom en underkänd kontroll kan vara väntad.
- Planformens gränser är avskrivna från `zeus_byggplan_kontroll`. Ändras de där ska `planform` ändras här.

Kravprovens kod kommer från projektrepot. Den körs bara om 435:s egen kontroll av tillåten kod godtar den och repot
saknar symlänkar som pekar ut, med nodes rättighetsspärr (läsa i projektrepot, inte skriva), utan nätfunktioner och
utan sessionens miljövariabler. Som i 435 är det ett skydd mot misstag, inte mot en fientlig skribent. K1 öppnar
projektets sidor i Chrome på samma sätt som grinden gör. Kör därför bara verktyget mot Zeus egna projektrepon.
