# X5: publiceringsmandat och projektets repo

- Ägare / reserv: Codex / Claude.
- Gren: `codex/x5-mandat-374`, PR #1157.
- Mål: publicera före egen repopost skapar ingen delad repokoppling eller lokalt bygguppdrag. Byggplanen beställer projektets egen repopost genom 186.
- I drift fick Elpriskollen sitt eget repo klart den 27 november kl. 13.27 CET. Publiceringsmandatet tillkom kl. 19.01 CET.
- PostgreSQL 16 provar mandat före och efter eget repo, befintlig delad koppling och import. Historiska fixturer för den lokala byggvägen väljer nu delat repo uttryckligen.
- CI-rättning efter `75eaf022`: den gemensamma databaskedjan provar 364 separat. Installation och återställning av 374 hoppar bara över 364:s självtest när det saknas. När det finns kontrolleras källans md5 som förut.
- SHA-256 för den rättade migrationen är `862584c24d8786aa583af5f8112edbb047ffc231ec63b6f83f4f277ab4313771` och för återställningen `bf048288d7942c8bafa0eec67a825dd660642619aaa68346d87fa7613e0f33cb`.
- Main `ef25ef2e` intagen. Reservationerna för K7 och ägarordern finns kvar, 373 står kvar i drift, och v3 är ombyggd.
- CI efter main-merge: databaskedjan försökte köra fixturhjälparen för 374 utan projekt-id. Katalogproven väljer nu mängdreturnerande funktioner utan argument, som nattkörningen.
- Nästa steg: fristående granskning av PR-versionen, grön CI, Tobias mergebeslut och versionsbundet drift-ja.
