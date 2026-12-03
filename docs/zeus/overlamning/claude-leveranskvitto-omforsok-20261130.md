# Ett omförsök för prisprovets leveranskvitto

Codex tog över som angiven reserv efter den dokumenterade pausen. Prov 1.6 passerade den 1 december. [Provkvitto](https://github.com/Carneteg/Project-Zeus/issues/1134#issuecomment-7300512544)

Reservvägen innan migration 400 kan öppna ett andra prisprov för samma merge-revision om första provet saknar priser eller mottagen besöksrad. Innehållsprovet enligt 400 behåller sina projektkriterier, sitt andra prov och sitt ärende för kvarstående brister. Båda vägarna väntar högst 120 sekunder från serverns sparbekräftelse och gör en slutlig avläsning. Databasen bedömer besöksradens faktiska tid i det lagrade provfönstret.

- Ägare och reserv är Codex respektive Claude.
- Grenen är `claude/leveranskvitto-omforsok`. Integrationen utgår från `b4a110083aef35509cf14788527400f94484fd2e` i #1294. Slutrevisionen anges i det versionsbundna granskningsutlåtandet.
- Nästa steg är fristående granskning och obligatorisk CI på samma revision. #1294 går in före #1198. Merge följer gällande mandat.
- Uppdaterad 2026-12-03 av Codex efter Tobias beslut om 400. Andel byggorder godkända på första försöket var 15 av 43 vid senaste kvitterade SELECT den 2 december. [SELECT-kvittot](https://github.com/Carneteg/Project-Zeus/blob/main/docs/zeus/overlamning/codex-g0-intag-problemkalla.md) · [#1198](https://github.com/Carneteg/Project-Zeus/pull/1198) · [Stängningskvitto #1210](https://github.com/Carneteg/Project-Zeus/pull/1210#issuecomment-7370052641) · [#1294](https://github.com/Carneteg/Project-Zeus/pull/1294)
