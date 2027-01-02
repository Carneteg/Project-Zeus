# Isolerad prövning av målbevis i #1922

Endast fiktiva data. Ingen inkoppling i Zeus. Granskningen [8302412311](https://github.com/Carneteg/Project-Zeus/issues/1243#issuecomment-8302412311) gäller tidigare versioner. Koden i scripts/malbevis_1922.py är oförändrad. De skärpta kontrollerna ligger i testmodellen.

## Lokal reproduktion från reporoten

```sh
python3 -B -m unittest discover -s tests -p 'test_*1922.py' -v
python3 -I -B tests/isolated_1922/test_transaktion_1922.py
```

Första kommandot ska hitta de tio ursprungliga proven och ytterligare elva i paketet isolated_1922. Det andra provar även återläsning i ny process via en serialiserad minnesbild. Det finns ingen garanti om hållbarhet vid strömavbrott. Den avsiktligt försvagade kontrollen i separat kopia ska släppa igenom en gammal revision.

## Avslut och historik

1. Kontrollera behörighet för projektet även vid återläsning. Denna modell antar att behörigheten redan har verifierats. Matcha projekt, mål och revision. Läs sparad effekt innan ny plan eller aktuell revision prövas. Identiskt underlag ger replay och avvikande underlag conflict. I kontraktsprovet jämförs hela det normaliserade underlaget. De enklare låsproven använder syntetiska kvitto-ID:n.
2. För en ny effekt krävs aktuellt godkänt kontrakt och exakt vald plan, hash, kravbindning och granskad release. Ny effekt och en händelse hör ihop i samma transaktion. En förlorad kvittens får inte skapa en ny händelse.
3. Läs aktuell målstatus separat ur sparad effekt och aktuell godkänd revision. Historisk replay ger aldrig en annan revision statusen achieved. En redan uppnådd revision är historiskt bokförd även när planen ersätts. Det innebär ingen attestering av ersättningsplanen. Frånvaro av effekt skiljs från exempelvis felaktigt kvitto och utgången mätning.
4. I en möjlig PostgreSQL-koppling behövs 390:s arbetsradslås, projektets rådgivande lås och raden i board_projects samt vald planrad. Behåll motorns låsordning och vänteläge vid upptaget projekt. Läs om aktuell kedja under låsen. 229 och 466 använder olika lås och 400 kan ersätta en plan. En unik nyckel per projekt, mål och revision kompletterar låsen. Bara vinnande insättning får ge händelse. SQLite BEGIN IMMEDIATE prövar inte PostgreSQL:s lås.

## Källbyte efter leverans

Dagens regel kräver godkännande före eller vid planbeslut och leverans därefter. Ett senare beslut om enbart ny källa kräver därmed ny plan och leverans. Det särskilda provet använder senare beslutstid, nytt kvitto på gammal leverans och därefter ny plan med ny leverans. Den gamla observationen får aldrig flyttas.

Ett möjligt alternativ är ett separat godkänt återbruk av en exakt release. Det förutsätter ett uttryckligt beslut om undantag från tidsregeln med ny revision, samma verifierade krav och kriterium, identifierad tidigare plan, bindning och release, belagd oförändrad produkt och en ny oberoende mätning efter beslutet från rätt källa. Vid ändrade krav, oklar härkomst eller återkallelse måste detta nekas. Det skulle undvika ombyggnad enbart för mätning men ändrar dagens beslutsregel. Inget sådant godkännande antas. Alternativet är inte aktiverat.

## Tillitsgräns

UUID-strängar är fiktiva ställföreträdare för betrodda databas-ID:n i samma identitetsrymd. Visningsnamn godtas inte. Olika ID:n bevisar inte organisatoriskt oberoende. Bindningen kommer som positiv bigint från 143 och omvandlas för båda sidor till kanonisk decimaltext. Booleska värden och strängar används inte som ersättning. Fryst kriterium och källa måste hämtas ur beslutet. Modellens uttryckliga åldersgräns i sekunder är enbart testdata. En utebliven eller ogiltig gräns stoppar nya effekter. Gränsen gäller vid bokföring. Varken ålder eller en ändrad plan skriver om sparad historik.

Ingen ny behörighet, budget, migration eller drift följer av dessa prov.
