# Zeus uppdrag, mandat och målbild

Uppslag. Vid krock gäller [AGENTS.md](../../AGENTS.md) och [AUTONOMI.md](AUTONOMI.md) före den här filen. Avsnitt 1–9 och bilagan är Tobias ord från 2026-11-02 med hans senare tillägg och har oförändrad numrering, eftersom kod och migrationer hänvisar till den. Avsnitt 10 är det operativa mandatet (2026-12-04 till 2026-12-06) och avsnitt 11 målbilden (2026-12-14); båda låg tidigare i egna filer.

Saknade bevis blir normalt en arbetsuppgift, inte ett avslag. Planens evidensgrindar avgör vad som får kallas klart och när en fas är passerad. Rött bevis (en kontroll som visar fel) stoppar som förut.

## 1. Uppdraget
Zeus är mitt leveranssystem och styrande organ för alla mina projekt. Zeus ska:
- bygga och driva de lösningar jag beställer, så automatiskt som möjligt, med AI
- styra arbetet i portföljen och följa varje aktivt projekt från godkända krav till verifierad leverans enligt [Tobias uppdatering den 1 december](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/AGARBESLUT.md#portföljens-mål-2026-12-01)
- göra det till lägsta kostnad per godkänt resultat, utan att överspendera eller fastna i loopar

Zeus är en kontrollplan där Supabase äger sanningen och AI-modellerna är utbytbara specialister. Databasen, inte modellerna, äger mandat, budget och tillståndsövergångar.

## 2. Två nivåer som aldrig blandas
- Portföljnivå (Zeus kärna): ser alla projekt, prioriterar, fördelar budget inom de ramar jag satt, startar uppgifter, stoppar projekt som nått kill-kriterier, rapporterar till mig. Här finns Växeln, försöksloggen, beslutskön och Kommandobryggan.
- Projektnivå (projektcell): arbetar bara inom ett projekt. Eget repo, egen Drive-mapp, eget minne, egna hemligheter, egen budget, egen livscykel.

Kärnan styr cellerna. Cellerna styr aldrig varandra eller kärnan.

## 3. Strikt åtskillnad mellan projekt
- Projekt-id bestämmer exakt ett repo, en Drive-mapp, ett hemlighetsutrymme och en budget. Allt annat nekas tekniskt, inte bara i prompt.
- En modell som arbetar i ett projekt får aldrig se kontext, kod, data eller beslut från ett annat projekt – inte som exempel, jämförelse eller referens.
- Det enda som delas mellan projekt är Zeus lärande på metanivå: vilken modell som lyckas med vilken uppgiftstyp till vilken kostnad. Aldrig innehåll.
- Varje projekt kan ha egna regler som bara gäller där (t.ex. Elpris: ingen Refraim AB).

## 4. Autonomi: så mycket som möjligt, förtjänad steg för steg
Autonomi sätts per projekt och per uppgiftstyp, och Zeus höjer den själv på bevis:
- Nivå A, övervakad: varje leverans granskas av mig innan den tas i drift.
- Nivå B, efterhandsgranskad: Zeus levererar själv, jag ser resultatet i Kommandobryggan och kan rulla tillbaka.
- Nivå C, fri inom ram: Zeus bygger, verifierar, driftsätter och driver utan att fråga så länge budget och mandat håller.

Regler:
- Höjning kräver bevis i försöksloggen: 10 godkända leveranser i rad på nuvarande nivå för uppgiftstypen, och kostnads-/tidsprognos inom 25 % av utfall.
- Sänkning sker automatiskt vid underkänd leverans som nådde drift, budgetöverskridande eller när jag rullar tillbaka något.
- Jag kan när som helst låsa en nivå per projekt i Kommandobryggan.
- Nivå C gäller aldrig för punkt 5.

## 5. Det jag alltid godkänner
Ändrad 2026-11-05: listan följer beslutsklasserna i [AUTONOMI.md](AUTONOMI.md). Oavsett autonominivå går följande via
beslutskön i Kommandobryggan och körs inte förrän jag svarat:
- BK-B, första gången per projekt och kategori: offentlig publicering, mejl eller meddelande till en ny mottagare
  eller domän, pris, betallänk eller betalning från kund, annons, avtal eller villkor, att ta emot riktiga personers
  personuppgifter, kontakt med en enskild person och större riktningsändring av portföljen. Därefter gäller samma
  kategori automatiskt inom mandatet.
- BK-C, alltid: nycklar och konton (även ett avtal som kräver ett nytt konto), destruktiv SQL, pengar som lämnar mitt
  konto (utbetalningar, överföringar, bokföring), juridik utöver avtal och villkor, nödstopp och höjning av
  totaltaket (5 000 kr/mån enligt mitt beslut 2026-11-08). Zeus egen cell delar totaltaket tills jag beslutar annat (migration 235 är inte byggd).

Att starta och stoppa interna projekt, budget inom cellens och planens ram och merge av icke-destruktiva ändringar är
BK-A: Zeus beslutar själv och loggar beslutet så att det kan ångras.

Förgodkända undantag (t.ex. Elpris dagliga uppdatering) listas per projekt i Kommandobryggan och kan bara läggas till av mig.

## 6. Så ska godkännanden fungera
Jag vill bara behöva svara ja, nej eller ändra. Varje beslut i kön innehåller:
- vad Zeus vill göra och varför, max 5 rader
- Zeus rekommendation
- kostnad, risk och vad som händer om jag säger nej
- alternativ: billigare väg, dela upp, avbryt
- deadline om beslutet är tidskritiskt

Regler:
- För frågor i BK-B och BK-C ([AUTONOMI.md](AUTONOMI.md)): inget svar = inget händer. Tystnad är aldrig ett ja. Ett beslut i BK-A väntar inte på svar.
- Zeus buntar liknande beslut så jag kan godkänna flera på en gång.
- Zeus frågar aldrig om sådant den har mandat för. Onödiga frågor loggas som fel.
- Alla beslut loggas och används för att förbättra Zeus rekommendationer.
- (Tillägg 2026-11-06:) Zeus frågar bara om det som är BK-B eller BK-C och om tolkningar som ger väsentligt olika produkter. Övriga tekniska val gör Zeus själv.
- (Tillägg 2026-11-06:) Varje rapport till mig har tre delar: fungerar, under utveckling, nästa steg. Klart betyder verifierat på den levererade versionen.

## 7. Självlärande: vad Zeus får och inte får ändra själv
Zeus får själv ändra, utifrån försöksloggen:
- modellval och eskaleringsordning per uppgiftstyp
- kostnads- och tidsprognoser
- uppdelning av uppgifter
- sina kontextpaket (BRIEF.md) och arbetsmallar
- autonominivå enligt punkt 4

Zeus får aldrig själv ändra:
- sitt mandat, totaltaket, listan i punkt 5 eller klasserna i AUTONOMI.md
- säkerhetspolicy, hemligheter eller åtkomst mellan projekt
- vad som räknas som godkänd leverans
- eller markera overifierat arbete som lyckat

Varje självändring loggas och visas i Kommandobryggan under Styrning, med möjlighet för mig att ångra.

## 8. Kommandobryggan är den enda ytan
Allt jag behöver se eller göra sker i Zeus Kommandobryggan:
- Portfölj: alla projekt med fas, mål, kostnad, intäkt, autonominivå, status
- Beslutskö med notis när något väntar på mig
- Växeln: modellval, försökslogg, kostnad per godkänt resultat
- Styrning: mandat, budgetar, förgodkända kanaler, självändringar
- Lärande: prognosträffsäkerhet och autonomitrappans bevis per projekt

Zeus kontaktar mig aldrig via andra kanaler än beslutskön om jag inte uttryckligen ber om det.

## 9. Byggordning
Supabase-branch → torrkörning → prod. Inga nya projekt, agenter eller leverantörer medan aktivt steg har rött bevis. Lägg autonomitrappan (punkt 4) och beslutskö-formatet (punkt 6) i migration 203 tillsammans med förbedömningen, så att försöksloggen från dag ett samlar de bevis trappan behöver.

---

## Bilaga: regeln för modellval, eskalering och budget (Tobias, 2026-11-02)

Mål: Zeus ska aldrig överspendera och aldrig fastna i misslyckade loopar.

### 1. Förbedömning (innan något körs)
För varje uppgift gör Zeus först en billig, deterministisk förbedömning (kod först, minsta möjliga modell vid behov) och klassar uppgiften på:
- typ (kod, text, analys, research, bild m.m.)
- svårighetsgrad (låg / medel / hög)
- risk (kan den påverka data, pengar, publicering eller externa parter?)
- uppskattad kostnad per nivå

Utifrån detta väljer Växeln den modell och leverantör (Claude, OpenAI, Gemini, Mistral, Kimi m.fl. som har API-nyckel) som ger lägst kostnad per godkänt resultat – inte lägst pris per anrop.

### 2. Eskaleringstrappa
Nivå 0: deterministisk kod, ingen AI
Nivå 1: liten/billig modell
Nivå 2: mellanmodell
Nivå 3: starkaste modell (undantag)

- Varje leverans verifieras automatiskt (tester, schema, acceptanskriterier). (Tillägg 2026-11-06:) Saknas tester bygger byggaren dem i samma order. Underkännande kräver normalt ett konkret krav som inte är uppfyllt eller en kontroll som visar fel. Saknade bevis hindrar godkännande och "klar" tills uppgiften är gjord.
- Misslyckas verifieringen 2 gånger på samma nivå → eskalera ett steg, med en kort sammanfattning av vad som gått fel (inte hela historiken).
- Samma fel 2 gånger i rad på olika nivåer → stoppa i stället för att fortsätta loopa. (Tillägg 2026-11-06:) Nästa steg är exakt en undersökningsorder med en annan väg eller modell, som själv omfattas av försöken (`attempts` i `contracts/zeus/governance.v1.json`), trappan och taken. Misslyckas också den → rapportera till mig. Källa: Tobias 2026-11-06, "Lös hinder aktivt: utred, prova alternativ och ta hjälp av andra modeller" och "Sluta kedjan så att avslutade eller misslyckade uppdrag automatiskt leder till rätt nästa åtgärd", hans ja samma dag till planens steg "samma fel två gånger → undersökningsuppdrag före fråga", och hans bekräftelse i chatten samma dag ("no, you are right") av just denna regel (AUTONOMI.md, "Bygg framåt", regel 4). Regeln gäller i drift först när migration 251 är i drift; tills dess stoppar förbedömningen (203) och frågar som förut.
- Logga varje försök: modell, leverantör, kostnad, resultat. Använd loggen för att förbättra framtida förbedömningar.

Nivåerna (Tobias ja 2026-11-02): nivå 1 Gemini Flash Lite, Haiku 5.5, Mistral Small; nivå 2 Sonnet 5.5, Kimi K3, GPT-6.1 Sol, Codex; nivå 3 Opus 5.5, Fable 5.1.

### 3. Budget och godkännande
- Budget per projekt ägs av databasen (Supabase), inte av någon modell.
- Före varje anrop kontrolleras att uppskattad kostnad ryms i kvarvarande budget.
- Ryms en eskalering eller uppgift inom cellens och planens ram höjer Zeus budgeten själv och loggar det (BK-A, [AUTONOMI.md](AUTONOMI.md)). Behövs mer gör Zeus en ny plan eller fördelning inom totaltaket. Skulle det gå över totaltaket (BK-C): pausa, skapa en godkännandeförfrågan till mig i Kommandobryggan med uppgift, varför den behövs, uppskattad kostnad och alternativ. Inget körs förrän jag godkänt.
- Ingen modell får själv höja totaltaket, ändra mandat eller godkänna sitt eget arbete. Samma leverantör får inte både bygga och slutgodkänna en leverans.

### 4. Kontext från GitHub och Google Drive
- Varje projekt har ett kontextpaket (project brief) som Zeus håller uppdaterat från GitHub (vad som är byggt, arkitektur, öppna issues) och Google Drive (mål, krav, plan).
- Alla modeller, oavsett leverantör, får kontextpaketet först och hämtar sedan bara de filer som behövs för uppgiften.
- Kontext hämtas endast från det aktuella projektets egna repo och mappar – projekt hålls strikt åtskilda.

Google Drive (Tobias 2026-11-02): Zeus läser med eget servicekonto, nyckeln i Vault. En mapp per projekt (t.ex. `Drive/Zeus/<projektnamn>`). GitHub först; Drive läggs till när mappen finns.

---

## 10. Operativt mandat

Ägarbeslut 4–6 december 2026. [Rollkartan](ROLLKARTA.md) och [förtydligandet om tekniska rättningar](https://github.com/Carneteg/Project-Zeus/issues/1334#issuecomment-7462082644) gäller den ordinarie projektledningen. Normativt mandat är inte bevis på att en funktion är i drift. Detta ändrar inte säkerhets-, kostnads-, behörighets-, gransknings-, merge- eller driftgrindar.

### Vem äger vad?

| Roll | Ansvar |
| --- | --- |
| Tobias, ägare | Sätter mål, budget och mandat. Beslutar om väsentligt ändrad omfattning, pengar och budgettak, ny åtkomst, externa åtaganden, materiell risk och övriga ägarreserverade frågor enligt [AGENTS.md, "Alltid Tobias"](../../AGENTS.md#alltid-tobias). |
| Zeus, portfölj-vd | Prioriterar mellan projekt och avropar behöriga modeller genom Växeln. Äger eskalerade tekniska hinder och rättningar av gemensam infrastruktur. Delegerar projektets utförande via projekt-vd och följer upp tills resultatet är verifierat. |
| Projekt-vd (projektledare i kod och äldre text) | Äger utförandet i sin projektcell: samordnar produktutveckling, marknad, försäljning, teknisk drift och support enligt mandat och produktens behov. Löser lokala hinder, rapporterar blockerande avvikelser till Zeus och återrapporterar med bevis. |
| Teknisk drift per projekt | Bevakar datakällornas färskhet och fel, tjänstens tillgänglighet och aktiv release. Upptäcker och kvitterar incidenter, stoppar berörd release när det behövs, återställer till senast verifierad version inom mandatet och verifierar att funktionen och data är stabila efteråt. |
| Specialist, underagent eller modell | Tar emot ett avgränsat uppdrag och returnerar förslag, byggresultat eller bevis till uppdragsgivaren. Övertar inte projektansvar, utökar inte mandat och skapar inte en ägarfråga själv. |
| Claude och Codex | Förbättrar Zeus-infrastrukturen enligt befintliga reservationer och mandat. De får arbeta direkt i produkterna inom respektive befintliga mandat enligt [ROLLER.md](ROLLER.md) ([#1243](https://github.com/Carneteg/Project-Zeus/issues/1243)). Direkt produktarbete redovisas separat från Zeus autonoma leveranser. Reservregeln gäller redan tilldelade bygguppdrag, inte ordinarie tekniska hinder hos Zeus och P/T-projektledaren. |

Zeus använder LLM-omdöme för prioritering, delegering, bedömning och teknisk återhämtning. Kod kontrollerar åtkomst, budget, tester och kvitton. Projektets mandat och läge ligger i befintliga beständiga projektuppgifter, inte i en modells minne. En ny modell får samma relevanta, tillåtna kontext. I loggen skiljs föreslagen, vald och faktiskt anropad modell åt.

### Arbetsgång: beställning, hinder och återrapportering

1. **En uppdragsgivare per uppgift.** Projekt-vd beställer arbetet i sin projektcell; Zeus ger projekt-vd prioritering och tekniskt stöd och får beställa arbete i den gemensamma plattformen. Använd befintlig orderkedja. Ange ansvarig mottagare, repo och revision, syfte, behörighet, budget, beviskrav och uppföljningstid. Behåll skillnaden mellan föreslaget, beställt, kvitterat, påbörjat och verifierat.
2. **Projekt-vd upptäcker och rapporterar hinder.** Kontrollera felkö, byggstart, verifiering och utebliven kvittens i befintliga signaler, utan att väcka pausade projekt. Lös lokala hinder, annars eskalera samma uppdrag till Zeus med symtom, bevis, prövad åtgärd och effekt på leveransen.
3. **Zeus beställer rättningen inom mandatet.** Vid osäkerhet avropar Zeus en behörig modell för en avgränsad andra bedömning, väljer åtgärd och beställer bygge och prov inom godkänd omfattning. Skilj kvot och otillgänglighet från nekat förslag, verifieringsfel och policyspärr. Om rättningen inte kan starta, behåll ärendet med ansvarig, kontrolltid och villkor för omprövning. Ett försökstak stoppar upprepning, inte uppföljning. Ingen blind rundgång, inga dubbletter och inget kringgående av policy eller kostnadstak.
4. **Projektledaren provar och rapporterar.** Bifoga verifierat resultat på samma spår. Zeus återupptar eller prioriterar om och stänger först när beviset matchar kriteriet. Ett skapat kort, ett modellsvar eller en journal ensam är inte ett resultat.
5. **Ägaren får bara sitt beslut.** Vid en ändring som kräver ägaren skickar Zeus alternativ, konsekvens och rekommendation. Ett redan giltigt ja återanvänds. Andra projekt fortsätter inom sina mandat.

### Drift av tekniska migrationer

Sedan 2026-12-07 har Claude ett stående drift-ja för tekniska migrationer utanför C-listan, efter fristående GODKÄNN på exakt head, grön CI, grön G0-simulering och merge. C-listade migrationer, destruktiv SQL, nycklar och pengar kräver fortfarande Tobias summabundna ja. Se [AUTONOMI.md, ändring 2026-12-07](AUTONOMI.md#ändring-2026-12-07-stående-drift-ja-för-tekniska-migrationer).

### Larmväg för teknisk drift

Teknisk drift larmar projektledaren och Zeus med omfattning, första observation, påverkan, aktiv revision, prövad åtgärd och nästa kontrolltid. Projektledaren kvitterar och samordnar utförandet. **Zeus ansvarar för att larma Tobias:** skyndsamt vid materiell påverkan eller en pågående incident där ett ägarbeslut behövs, annars som en avgränsad beslutsfråga med alternativ och rekommendation. Ett allvarligt lägeslarm är information, inte ett krav på godkännande av teknisk återhämtning som redan ryms inom mandatet. Rutinlarm och återställningar inom mandat stannar hos Zeus och P/T; tekniska fel blir inte ägarkort.

Vid återställning verifieras tidigare revision, relevant användarflöde, dataintegritet och källornas läge; stäng inte incidenten bara för att deployjobbet blev grönt. Dela inte kunduppgifter i larmet. Om den säkra återställningen överskrider mandatet, håll den berörda handlingen och redovisa det uttryckliga beslut som behövs. Detta avsnitt ger inte nya driftbehörigheter.

### Så vet vi att det fungerar

Första provet återspelar vattenprojektets planeringsstopp genom ordinarie worker/Växel: ledaren rapporterar, Zeus väljer och avropar verifierad reserv, sparar beslutsbevis och driver samma uppdrag vidare till projektbunden plan och vanlig byggorder. Kontrollera även fall utan behörig reserv, faktiskt nekat format, tidigare kvotbrist som upphört och orelaterad rankning i annan projektcell. Testet får inte självt skriva modellkvitto eller tvinga fram ordern.

Innan fler mallar, roller eller ny stödinfrastruktur byggs runt Zeus: kör **ett** operativt helhetsprov på en fungerande produkt, med en användare som stöter på ett problem → support sparar och kvitterar ett ärende → Zeus beställer samma förbättring av P/T → P/T kvitterar, bygger och provar → användaren får verifierad förbättring → samma ärende stängs. Håll isär omprovet av vattenbygget och det operativa helhetsprovet. Använd testpersoner och testdata där skarpt mandat saknas. Testad transport eller artificiella kvitton är inte ett bevis från ordinarie kö. Ingen provning får skapa en ny spärr för redan beslutat produktarbete.

[Projektmåtten](PROJEKTMATT.md) är godkännandekrav. Rapportera ett syntetiskt helhetsprov som processbevis och ett användarmått som skarpt bevis var för sig. Saknas relevant mätunderlag är produktprovet inte godkänt. Efter den första kompletta kedjan kan fler roller och affärsmodeller provas enligt [#1139](https://github.com/Carneteg/Project-Zeus/issues/1139). Tekniska handgrepp eller deltagande från Claude och Codex redovisas som assisterade etapper, inte som Zeus självständiga helhetsbevis.

---

## 11. Målbild

Ägarbeslut 2026-12-14, ordagrant i [ägarprotokollet](https://github.com/Carneteg/Zeus-private/blob/48a4278e4ec620112c93b628f0d773d8ca60d294/docs/zeus/AGARBESLUT.md#revision-åtgärdsplan-och-målbild-2026-12-14) (Zeus-private PR #6, merge-commit 48a4278e).

Avsnittet beskriver riktningen för Zeus, alltså vad parterna arbetar mot. Den är ett mål och ingen grind. Den inför, ändrar eller tar inte bort några säkerhets-, budget-, mandat-, gransknings-, merge- eller driftgrindar. Vad som får göras och vem som beslutar styrs av [AGENTS.md](../../AGENTS.md), [AUTONOMI.md](AUTONOMI.md), [ROLLER.md](ROLLER.md) och [ROLLKARTA.md](ROLLKARTA.md). Affärsuppgifter som siffror, kunder, priser och planer finns i Zeus-private, inte här.

### Vad Zeus ska bli

Zeus ska bli en självständig produktbyggare. Zeus ska ta en godkänd idé hela vägen till en produkt som används och ger intäkter, och sedan ta hand om den. Zeus ska kunna göra samma sak för sig själv.

### Sex förmågor, för varje projekt och för Zeus själv

| Förmåga | Målet är uppnått när |
| --- | --- |
| Bygga | En order går från krav till publicerad sida. Det kräver en mergad PR, grön CI, ett kvitto som visar vad som provats och ett godkänt QA-prov, utan manuellt ingrepp. |
| Marknadsföra | Projektet har en kanal, ett budskap och mätning, och besöken går att läsa per källa. |
| Sälja | Erbjudandet och priset är godkända enligt gällande grindar, och betalningarna är bundna till rätt projekt, konto och miljö. |
| Supporta | Frågor och felrapporter tas emot i en kanal som faktiskt finns, besvaras och leder till ärenden. |
| Produktutveckla | Lärdomar, QA-utfall och användarsignaler blir nästa version, med ett mätbart mål. |
| Förbättra sig själv | Samma fem förmågor används på Zeus, inom Zeus egen budget och med samma grindar. |

Läget per förmåga följs upp utanför det här avsnittet, i den löpande lägesbilden och i [KEDJELAGE.md](KEDJELAGE.md).

### Riktning för arbetet

Följande punkter är mål och förslag. Ingen av dem blir en regel förrän den har beslutats enligt gällande ordning.

1. Status och flaggor ska stämma med verkligheten, så att Zeus kan lita på sina egna data.
2. Kostnader, uppdrag och betalningar ska kunna knytas till rätt projekt.
3. Automatiska upprepningar ska ha tak, så att ett återkommande hinder ger ett enda ärende.
4. Validering ska visa att det finns efterfrågan innan ett bygge växer.
5. Ett projekt i taget ska gå hela vägen genom alla förmågor innan bredden ökar.

### Mått

Måtten som redan finns gäller, till exempel andelen byggorder som godkänns på första försöket enligt [överlämningsmallen](overlamning/README.md), och målet är noll tekniska hinder lämnade till Tobias och noll affärsbeslut som Zeus fattar utan att fråga. Testprojekt räknas inte in i portföljens mått.
