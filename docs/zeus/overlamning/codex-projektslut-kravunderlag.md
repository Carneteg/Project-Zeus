# C7 Förbereda fristående projektgranskning

PR #1257 på `codex/projektslut-kravunderlag` bygger på #1234 `a7cf672d24a3394470c3f5ecfcd25d564357d235`. Migration 397 reserverades efter en kontroll av 35 aktuella Git-träd. Codex bygger, fristående Codex-underagent granskar och Claude är reserv.

En styrkt 394-release för en aktiv 390-pilot utlöser ett nollbudgetuppdrag i `agent_tasks`. Ordinarie verifieraren kan hämta upp samma arbete om den positiva 394-raden redan fanns. Samma 394-uppgift kan bara få ett 397-uppdrag. 394:s befintliga bindningskontroll körs om för både läsning och sparande och omfattar aktuella krav, plan, mandat, nödstoppsläge och registrerat 393-kvitto.

Den ordinarie arbetaren erbjuder `projektslut_kravunderlag` när Vercels befintliga lästoken och den befintliga GitHub App-identiteten finns. GitHub får en läsinstallation för ett enda projektrepo via #1234:s beprövade läsport. Arbetaren läser faktisk release före och efter Git-läsningen. Underlaget binder den registrerade repoidentiteten, varje accepterad order, det sammanslagna trädet och den driftsatta releasen till den frysta kravversionen och de låsta mandatkriterierna. Uppgiften har ingen modellväg. Tjänstrollen är samma betrodda behörighetsnivå som i 394.

En sparad händelse har ett stabilt bevis-ID. Samma claim får samma bevis-ID vid omspel. Tillfälliga läshinder återgår till kön. Efter högst tre försök avbryts uppgiften och hindret syns i det befintliga tekniska projektärendet. Arbetaren skiljer saknad Git-proveniens och avvikande release från läsproblem. Rollback tar kölåset innan kontrollen och spärras medan 397 har en aktiv eller omtagbar köpost. Ett färdigt underlag förblir läsbart i loggen efter återställning.

`sh tests/db/projektslut_verifierare_392.sh <lokal testdatabas>` använder befintlig kastbar 390/392/393/394-fixtur. PostgreSQL-provet kör de riktiga kö- och rapport-RPC:erna. Git- och Vercel-leverantörssignaler är fixturer där. Provet täcker också samtidigt sparande i 394 och försök till återställning samt ett terminalt läsfel. `python -m unittest cloud.test_projektslut_kravunderlag` matar den riktiga Git-läsporten med objekt från ett lokalt Git-repo och fixtursvar i leverantörstransporten. Ingen provkörning kräver produktion, externa anrop eller modellbudget.

Det sparade underlaget har `project_requirements_verified=false`. Ärendet står kvar öppet. Nästa projektsteg ägs av Codex och omfattar en kompetent produktgranskare som är oberoende av samtliga verifierade byggarfamiljer och kan bära såväl frysta, observerade kriterier som faktisk releaseproveniens till 143. Den här uppgiften skapar ingen 143-granskningsrad eller leveransattest.

[#1234](https://github.com/Carneteg/Project-Zeus/pull/1234) · [#1233](https://github.com/Carneteg/Project-Zeus/pull/1233) · [#143](https://github.com/Carneteg/Project-Zeus/issues/143)
