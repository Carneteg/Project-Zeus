# Målbevis #1922 · isolerat PostgreSQL-prov

**Rättningsversion efter [Claudes prov på bace5f2e](https://github.com/Carneteg/Project-Zeus/issues/1243#issuecomment-8308427613).** Föregående version föll med 42601. Den här versionen har endast kontrollerats statiskt av Codex. Claude kör PostgreSQL-provet.

## Reproduktion i separat lokal miljö

Använd en vanlig användare på Linux, Python 3, skrivbar /tmp och en befintlig PostgreSQL 16-installation med alla fyra programmen i PATH. Från reporoten:

```sh
python3 -I -B tests/isolated_1922_pg/run.py
```

Kör inte model.sql separat. Skriptet skapar ett nytt lokalt kluster med privat Unix-socket utan TCP, startar om samma datakatalog och avslutar den. Det skickar inte vidare befintliga PG-inställningar. Inga nätanrop, paketinstallationer, tjänstekonton eller anslutningssträngar behövs. Ingen automatisk testupptäckt eller CI-koppling. NOT RUN betyder att ingen databas verifierats.

## Vad som ska prövas

- Revisionsbyte i en öppen transaktion ska blockera ett samtidigt avslut av revision 1. Läs tillbaka den andra sessionens isoleringsnivå och observera låsväntan före commit av revision 2. READ COMMITTED ska sedan ge `stale`, REPEATABLE READ ska ge `unsupported_isolation`. Båda kräver revision 2 med `no_effect` och noll effekter och händelser. Även READ UNCOMMITTED och SERIALIZABLE nekas.

- Två psql-sessioner försöker avsluta samma revision. Innan första commit ska andra sessionen bevisligen vänta på lås och inga effekter synas i tredje sessionen. Därefter krävs new, replay, en effekt och en händelse.
- Uteblivet kvitto, fel källa, fel plan, fel kravhash, annan bindning, fel release, negativt utfall, egen granskning och overifierad teknisk leverans ska stoppas. Detsamma gäller före leverans, i framtiden och en mikrosekund utanför den fiktiva giltighetsgränsen. Exakt gräns är tillåten.
- Samma tidpunkt i UTC och +01:00 ska ge replay med samma bevis. Typen timestamptz jämför tidpunkter. Anroparen måste leverera tidszonsbundna värden. Annan observation ska ge conflict.
- Avbruten transaktion och injicerat fel vid händelseskrivning ska lämna noll effekter och noll händelser. UPDATE, DELETE och TRUNCATE ska nekas separat via rättigheter för läsrollen och trigger för tabellägaren på beslut, effekt och händelse.
- Nytt beslut kräver föregående revision plus ett. Endast högsta revision gäller. X → Y → X återanvänder aldrig gammal revision. Två extra celler testar revision som ersatts respektive återkallats före bokföring.
- Efter omstart och borttagen arbetsrad ska tidigare sparade kvitton ge replay. Kontrollera två effekter med exakt två händelser, aktuella statusar no_effect respektive revoked och ingen återaktivering från historik.

Klart för oberoende bedömning först efter exit 0, serverversion, verifierad låsväntan och båda PASS-raderna på exakt granskad commit. Spara negativfallens utfall och eventuella avvikelser. Ingen sådan körning redovisas här.

## Gräns mot Zeus

Utgår från [390](https://github.com/Carneteg/Project-Zeus/blob/af73b76c96be6325e70720164eb33bb9101f307d/supabase/migrations/390_projektledare_verkstall.sql#L389-L467) och [143](https://github.com/Carneteg/Project-Zeus/blob/af73b76c96be6325e70720164eb33bb9101f307d/supabase/migrations/143_projekt_tillagg.sql#L109-L125). PostgreSQL-koden använder riktiga typer, unika nycklar, främmande nycklar, rättigheter, triggrar och transaktionslås. Det är en egen testmodell i lab. Inga Zeus-migrationer laddas.

work390 sammanför projektrad och valda slutbevis. binding143 har ett positivt kravversionsurval och syntetiska projekt- och planreferenser som i verkligheten måste härledas via uppdrag och granskning. Kriterium och mätkälla fryses i beslutet. Version 0 stöds inte. Låsordningen vid avslut är arbetsrad, rådgivande projektlås, projektrad, planrad för ny effekt. Modellen väntar vid lås för att mäta konkurrens. Den reproducerar inte 390:s SKIP LOCKED/NOWAIT, 229/400/466 eller hela motorns låsordning. Endast READ COMMITTED tillåts av finish.

Beslut, identiteter, projekttillhörighet, tid, verifierad 390-kedja, mätutfall och godkänd granskning är fiktiva indata. Behörig inläsning, bevisäkthet, verklig release, återkallat mandat och externa effekter verifieras inte. Beständighet gäller planerad kontrollerad omstart, inte strömavbrott. Ingen logik här får användas för faktisk målstatus.
