# Jev: kontrollerat prov, 2026-10-18

Jev är TypeSafes API för typade beslut via `POST /v1/systemone`, inte en chattmodell. Nyckeln ligger redan i Vault. `nyckelkontroll` v9 använder `GET /v1/models`; den sparade nyckeln svarade 200 i drift 2026-10-18 14:11:24 UTC (`status=fungerar`). Ingen nyckel ska klistras in på nytt.

`supabase/functions/jev-prova` är ett förslag till ett ägarstyrt, fast klassningsprov. Högst 200 Jev-anrop per arbetsyta och Stockholmsdygn (jev.prov_per_dygn, 247; taket delas med växelns klass typat_beslut och räknar också anrop som blev fel), ett prov per dag och arbetsyta (dagens idempotensnyckel; en andra körning samma dag svarar 429 "redan använt"), 0,01 kr reserveras före extern begäran, modellen `jev-1.13.0` får bara välja fakturering eller teknik för en syntetisk text. Det kopplas inte till växelns generella chattformat och fattar inget godkännandebeslut. Funktionen är **inte driftsatt**. Granska kod och kontrakt före driftsättning. Den förutsätter ett aktivt pris och aktiva budgetgrindar.

## Produktions-SQL, körd efter Tobias godkännande 2026-10-18

```sql
insert into public.zeus_model_prices
  (provider, model, tier, sek_per_mtok_in, sek_per_mtok_out, aktiv, kalla, kontrollerad_den)
values
  ('jev', 'jev-1.13.0', 'billig', 0.47, 0, true,
   'TypeSafe officiell prislista: 0,042 USD per miljon indatatokens, utdatokens gratis; konservativ omräkning 11 kr/USD ger 0,462 kr, avrundat uppåt till 0,47 kr',
   date '2026-10-18')
on conflict (provider, model) do nothing
returning provider, model, tier, sek_per_mtok_in, sek_per_mtok_out, aktiv;
```

Prisgrund: https://docs.typesafe.ai/models. 11 kr/USD är en försiktig kalkylkurs, inte en verifierad dagskurs. Kontrollera den före varje skarp prisuppdatering.

Torrkörning i Supabase-utvecklingsbranchen `jev-trial-20261018` (project_ref `bwdjxwyerprcfwrtbhaq`): `BEGIN`, samma `INSERT ... ON CONFLICT DO NOTHING`, `SELECT` visade aktiv `jev-1.13.0` med 0,47/0, `ROLLBACK`. Separat läskontroll gav 0 rader efter rollback. Vid den tidigare kontrollen före Tobias godkännande hade produktionen 0 Jev-prisrader; torrkörningen skrev inte till produktionen. Produktionsskrivningen efter godkännandet beskrivs nedan.

**Grind:** Automatisk godkännandegranskning stoppade den första produktions-INSERT:en. Efter branch-test och torrkörning godkände Tobias exakt SQL med ett uttryckligt "ja" 2026-10-18. Därefter kördes den en gång i Project Zeus produktion. `jev-prova` är fortfarande inte driftsatt och inget betalt Jev-beslut har körts. Läs `docs/OVERLAMNING.md` och begär Claudes granskning av `supabase/` och `sites-admin/`-ändringarna före merge och driftsättning.


## Rättelser och aktuell avgränsning, 2026-10-19

Migration **114**, redan i drift enligt överlämningen, innehåller den idempotenta prisraden, nödstoppet och dygnstaket i databasens reservationsgrind. Kör ingen ny migration för provet. Handlern läser dagens aktiva pris från databasen, avrundar kostnaden uppåt och godtar högst 21 000 tokens i vardera riktningen inom reservationen 0,01 kr.

Jev är fortsatt **pausad**. Sparad/verifierad nyckel betyder endast att modellistan är nåbar; den betyder inte att Jev är online i den generella växeln. Ingen aktivering, driftsättning eller betalt anrop ingår i PR-rättningen. Ett framtida prov kräver separat aktivering av ägaren och befintliga budget-/arbetsytegrindar.

Fel innan en begäran skickats och HTTP 401/403 bokförs som 0 kr. Vid timeout eller annat okänt utfall efter sändning behålls reservationen. När giltig usage har mottagits bokförs verklig databasberäknad kostnad även om beslutet eller slutkvittensen misslyckas. Nycklar och råa leverantörs-/databasfel returneras eller loggas aldrig.

Processavvikelse: nyckelkontroll v9 driftsattes historiskt från PR-koden före main. Den gamla Sites-kopian publicerades också efter beslutet att upphöra med Sites-publicering. Den kopian uppdateras inte igen. Denna PR återför kvarvarande källändringar till main via granskning; inga historiska versioner eller layoutkopior skrivs över.

## Jev i växeln: klassen typat_beslut, 2026-11-06 (migration 247)

Tobias 2026-11-06 godkände bygget och driftsättningen: *"yes, it is a working key. Yes to production"*. Statusen
ovan (pausad, växeln anropar inte Jev) gäller tills migration 247 och den nya växeln är driftsatta, i den ordningen.

- **Roll:** typade beslut och specifik dataklassning, aldrig validering av uppdrag, granskning eller kod. Hela
  regelverket står i `docs/specs/MODELLROLLER.md` avsnitt 4c.
- **API (samma som provet):** `POST https://api.typesafe.ai/v1/systemone`, Bearer, `{model, state, questions}` där varje
  fråga är `{type: "choice", instructions, criteria}`; svaret `{model, answers, usage}`. Bara `choice` är verifierad,
  så växeln godtar bara ett JSON Schema som går att uttrycka så (`supabase/functions/vaxel/jev.ts`).
- **Databasen:** klassen `typat_beslut` med en enda routningsrad `jev/jev-1.13.0`, spärren `zeus_jev_typat_beslut_guard`
  (Jev i ingen annan klass, typat_beslut bara hos Jev, schemats avtryck krävs) och `jev.prov_per_dygn` = 200.
- **jev-prova** (fortfarande inte driftsatt) reserverar nu i klassen `typat_beslut` med avtrycket av sina fasta frågor,
  eftersom spärren nekar Jev i `klassa`.
- **Öppet:** svarsformatet utöver fälten ovan är inte verifierat mot ett skarpt anrop. Växeln nekar okända fält i ett
  svar; ger Jev fler fält blir anropet fel (fail closed), aldrig ett beslut.
