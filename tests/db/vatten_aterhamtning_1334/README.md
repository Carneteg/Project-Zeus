# Vattenplanens tekniska stopp

Det isolerade provet kör den ordinarie planproducenten, workern, läsningen av ett riktigt lokalt Git-repo, Växelns Edge-funktion och PostgREST mot PostgreSQL 16. Endast leverantörernas och GitHubs yttre transport ersätts. Varje giltig modelltransaktion kopplas med trace_id och kvitto-ID till en faktiskt skickad begäran. Ursprungsincidenten gäller vattenprojektets uppgift 868433bb. [Ägaruppdrag #1334](https://github.com/Carneteg/Project-Zeus/issues/1334)

## Återspelning

Använd en separat checkout utan .env. På PATH behövs postgres, initdb, pg_ctl och psql från PostgreSQL 16, PostgREST 14, Node 24, Git, curl och Python med postgrest och PyJWT. Kör som en vanlig användare. Varje start får en egen databas och lämnar result.json och transport.jsonl i den utskrivna katalogen.

```bash
bash tests/db/vatten_aterhamtning_1334/kor.sh baslinje
ZEUS_1334_ROOT=/sökväg/till/kandidaten bash tests/db/vatten_aterhamtning_1334/kor.sh kandidat /sökväg/till/migrationen.sql
```

I en befintlig kastbar testdatabas kan integration.py köras med PostgRESTs port, en tom kvittokatalog och --lage baslinje eller --lage kandidat. Ange PGHOST, PGPORT vid behov, PGUSER och den lokala databasens roll. Databasnamnet är zeus_selftest_water1334. Använd ladda.py med källkatalogen för att generera driftens schemaordning och teststubbar. Den lokala startaren skapar fyra standardroller för den kastbara databasen.

## Verifierad baslinje

På 4118862b6406e9072d652a3cbb44eb7cc2fbef39 gav fem Opus-anrop fem lokala rader på 0,418 kr och workern läste README.md på sin egen uppgift och Git-revision. Försök sex fick **409 före leverantörstransport**. En modell nekades på kvot och sex på rollbehörighet. De fem modelltransaktionerna summerade till 2,09 kr i lokal redovisning. Driftens summa var 2,3111 kr. Fixturens kritiska dygnstak är 6 kr. Extern kostnad var 0 kr.

356 behandlade stoppet som ett nekat planförslag och lämnade incidenten hos Claude. Databasen hade noll händelser om nekat planförslag, noll planer och noll byggordrar. 261 tog inte incidenten. En testkörning med ett sjätte simulerat 429 från leverantören nådde däremot workerns ordinarie väntan på omtag.

Kandidatläget prövar samma fall, där ingen reserv har godkänd skriva-behörighet. Det kontrollerar Zeus ansvar, väntande ärende, fortsatt budget och uteblivna plan-/orderdubbletter. pgfall prövar separat negativa fall med ordinarie uppgift och läst historik. De tidigare sex proven med frysta syntetiska modellrader var felsökning. roller innehåller ett eget prov för rolltransporten och återrapporten.

## Senare positivt prov

leveransprov.py läser befintliga kandidatkvitton i samma lokala databas. Om något led saknas avslutas provet med felkod. Det läser reservens faktiska transport och betalningsrad, planens eget repokvitto, den ordinarie produktordern samt uppgift och leverantörsdata för Zeus och P/T. Skicka result.json från första stoppet, den samlade transportloggen inklusive den ordinarie återhämtningen och projektledarens faktiska uppdrags-ID.

```bash
python3 tests/db/vatten_aterhamtning_1334/leveransprov.py result.json transport.jsonl --manager PROJEKTLEDARENS_UPPDRAG
```

Den här baslinjen har inget bevis på godkänd reserv, slutförd produkt eller verifierad P/T-återrapport. Sakgranska rollinstruktionerna och återrapporten även när alla spår har kunnat kopplas. Styrförtydligandet finns på senare main a8931ddc. [PR #1335](https://github.com/Carneteg/Project-Zeus/pull/1335)
