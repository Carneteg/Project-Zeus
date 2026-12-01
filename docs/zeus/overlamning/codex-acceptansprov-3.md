# Acceptansprov 3 · Två samtidiga projekt

Körs från projektledarens ordinarie PG16-prov i `tests/db/projektledare_verkstall_390.sh`. Det avskilda provet återanvänder uppställningen från #1214, i en egen kastbar databaskopia. A:s ordinarie specialistärende är öppet och ägarens ordinarie affärsfråga är obesvarad. Båda projekten förfaller till körning och A ligger först. En separat session håller A:s arbetsrad låst under verifieringen och omstarten. Ordinarie `zeus_projektledare_svep_390` måste välja B förbi A. Provet jämför A:s tillstånd, mandat, ärenden, beslut, orderposter och händelser före och efter.

B måste gå från verklig byggorder till egna versionsbundna 376- och 143-kvitton, och därefter till `klar` hos projektledaren. Försök att använda A:s adress, workeridentitet och projektmapp för B nekas. B:s registrerade provkostnad visas genom ägarens `zeus_byggplan_lage` bara för B. En ny session återspelar publiceringssignalen och det ordinarie svepet och bevarar exakt en byggorder, ett leveranskvitto, en kravbindning, ett slutverifieringsärende och en övergång till `klar`.

Modellens granskarutfall, workerns pågående claim, PR-/publiceringssignalen och kostnadsbeloppet är fixturer. Skarpa data, extern publicering, leverantörskostnad och autonomi i drift återstår att verifiera. [Det kortade leveransramverket](https://github.com/Carneteg/Project-Zeus/pull/1226)
