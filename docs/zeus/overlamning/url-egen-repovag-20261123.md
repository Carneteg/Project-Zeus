# url-egen-repovag-20261123

- Mål: Spara Vercels produktionsadress i `zeus_projektbyggen.url` efter en lyckad driftsättning av `main` från projektets eget repo.
- Ägare / reserv: Codex / Cursor. Gren: `codex/url-egen-repovag`, bas `9621bfb2`.
- Gjort: Migration 351 ger den schemalagda provisioneringen en separat lease för redan färdiga egna repor. Arbetaren verifierar produktionsaliaset och dess driftsättning innan den registrerar URL:en via befintlig publiceringsfunktion.
- Prov: Pythonregressioner täcker väntande och felbundna driftsättningar. Ett isolerat PG16-prov med stubbar täcker lease, återförsök, mandat, nödstopp och återställning.
- Nästa steg: Granska exakt PR-head, kör obligatorisk CI och följ driftflödet. Läs därefter av en befintlig, behörig projektrad före och efter schemalagd kontroll.
- Hinder: `rokprov-sandlada` saknar avsiktligt publiceringsmandat enligt 343. Använd Elpriskollen om dess mandat och driftsättning kvalificerar.

- 2026-11-26: Synkad med main på `2ff1368e`. Kommandobryggan ombyggd och lokala prov passerade. Ny granskning och CI gäller den pushade versionen.

- Lokal synk mot main `23856ea2`: behåller kvittona för 363–366 och 351 som ej i drift. Produktionstest, kontrakt och reservationsprov gav 185 godkända och ett överhoppat. I lokal PostgreSQL 16 med driftlik bas gick installationen, självtestet 1/1 och återställningen.
- #1104 är inmergad på main `bdad74fe`. Synken tog in detta main innan push av #1035.

- 2026-11-27: Synkad med main `e36b85e2`. Båda ägarbesluten behölls. Produktionsadress, provisionering, svarsstorlekar, kontrakt och reservationer: 216 godkända, ett överhoppat.

- #1096: 351 väljer en godkänd byggorder med PR och head. Molnet läser merge-SHA från projekt-PR:n med läsbehörighet och sparar först när Vercels produktionsalias pekar på den committen. Fel SHA och omergad PR provas lokalt. Ändrad SQL behöver hashbundet drift-ja.
