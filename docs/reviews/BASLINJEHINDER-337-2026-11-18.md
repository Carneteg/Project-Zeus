# 337: stoppa återfrågeloopen

**Byggt:** ett verkställt ja följt av en avslutad analys utan sparad rapport ger ett tekniskt ärende hos Codex. Upprepade svep skapar inte nya frågor eller ärenden. En redan väntande dubblett blir inaktuell, med historiken kvar. Installationens backfill hanterar sådana frågor direkt.

Ärendet har projekt, ursprungligt ja, senaste uppdrag/händelse, fast säker felorsak och mall-/grindsignatur. Det är en läsbar ärendejournal med RLS och ägarens läsrätt; ingen ny exekveringskö eller automatiserad modellkörning. Ändrad mall/grind markerar redo_for_omprov, men beställer inget nytt försök. Ett nytt fel efter ett faktiskt nytt försök uppdaterar samma ärende. En sparad aktuell rapport stänger ärendet och får den vanliga Proceed-frågan.

**Kvar:** oberoende granskning, CI på slutversion, klassning och ordinarie ägar-/driftflöde. Ingen produktion är ändrad. 332:s rapportformat och granskningsfynd ingår inte i 337. Mingle är inte avblockerat bara för att återfrågan stoppas.

Tobias gav Codex övertagandet i chatten 18 november; ordagrant protokoll i AGARBESLUT.md. Ingen pushad Claude337-gren eller reservation fanns vid övertagandet. Reservationen och anmälda integrationsfiler finns i RESERVATIONER.json.

## Prov och återställning

`tests/db/baslinjehinder_337.sh` kör i en kastbar databas med319, via `tests/db/selftest.sh`. SQL-proven använder ett riktigt ja via authenticator och riktig analys-/nekandetrigger. De provar också befintlig dubblett vid installation, idempotens, pågående arbete, oförändrad begäran och ingen automatisk Proceed, sanering av händelsetext, ändrad mall, vanlig rapportfråga och interna rättigheter. En mutation som kopplar bort ärendegrenen måste fälla det verkliga flödet. Installations-/återställningsgrindar stoppar okänd källa. Rollback återför exakt originalkropp och ACL för270-funktionen, men bevarar ärendetabell/hjälpare och historik; den återför också originalets återfrågebeteende. Inga rader eller mallversioner raderas.

Intern lokal PG16/Docker-verifiering använder repo-Supabase-stubbar, utan nätanslutning, hemligheter, riktiga modeller eller produktion. Det är inte native-Supabasebevis, oberoende slutgranskning eller ett driftkvitto. 192 riktade Python-/kontraktstester: OK,1 överhoppat. Slutprovets faktiska resultat lämnas i #143.

## Synk med main efter #884

337:s riktade databasprov passerade före och efter installation av 332, med 333 och 315 på den lokala provbasen. Driftflödet hittar `zeus_selftest_baslinjehinder_337`. Dess tre kontroller passerade i båda baserna. 170 riktade Pythonprov kördes, varav ett miljöberoende hoppades över.
