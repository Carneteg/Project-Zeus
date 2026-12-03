# Överlämning för bemanning och kö enligt #1243

Uppdrag [#1243](https://github.com/Carneteg/Project-Zeus/issues/1243). Byggare Codex, teknisk reserv Claude. Gren `codex/zeus-bemanning-60-40-1243`, PR [#1246](https://github.com/Carneteg/Project-Zeus/pull/1246), avläst main `24c1ec936f7cf5d78c3fc9951d458424f42eb70b`. Tobias äger merge av styrfilerna. [Ordagrant ägarbeslut](../AGARBESLUT.md#bemanning-och-6040-den-1-december-2026).

## Överlämning per arbetsdel

| Uppdrag | Byggare / reserv | Verifierat läge och nästa prov |
|---|---|---|
| C5, Elpriskollens eget `PROJEKT.md` | Claude / Codex | Källfilen i produktrepot kunde inte verifieras från den här anslutningen. Läs giltig kravversion, release och ägarens ord i rätt repo. C5 spärrar både K2 och C6. [#1134](https://github.com/Carneteg/Project-Zeus/issues/1134) |
| K2, projektmallens `PROJEKT.md` | Codex / Claude | #1166 är mergad som `a59a1145`. Efter C5, pröva fristående provisionering och mallens skydd mot servering av styrfiler. [#1166](https://github.com/Carneteg/Project-Zeus/pull/1166) |
| K4, projektledarens senaste beslut och uppföljning i Kommandobryggan | Codex / Claude | K3 är mergad. C7 kräver faktisk projektpilot. #1242:s installerade 390 visar 2/2 självtester, medan projektets pilotutfall följs separat. Visa giltig roll, källa och uppföljningsdatum i ordinarie projektvy. [#1174](https://github.com/Carneteg/Project-Zeus/pull/1174) · [#1214](https://github.com/Carneteg/Project-Zeus/pull/1214) · [#1242](https://github.com/Carneteg/Project-Zeus/pull/1242) |
| K6, rollpanel och faktiska rollrader | Codex / Claude | #1168 är mergad som `74e0b909`, C11/375 finns enligt migrationsregistret. Verifiera Elpriskollens verkliga projektbundna rollrader i vyn. [#1168](https://github.com/Carneteg/Project-Zeus/pull/1168) |
| K9, Beställ funktion | Claude / Codex | Cursors klient och kontrakt är mergade i #1154 som `17ef0292`. Den återstående delen är det avsedda datalagret samt ordinarie ägar-RPC till uppföljd beställning. Den tidigare klient-PR:en behåller sin ägare och sitt kvitto. [#1153](https://github.com/Carneteg/Project-Zeus/issues/1153) · [#1154](https://github.com/Carneteg/Project-Zeus/pull/1154) |
| Ägarvyn och projektstatus | Codex / Claude | #1105, #1128, #1144 och #1174 täcker delar av den öppna #1116. Använd befintlig mockup och aktuellt klientprov för att identifiera återstående krav före en ny reservation. [#1116](https://github.com/Carneteg/Project-Zeus/issues/1116) |
| Växeln och projektmallen från gamla KÖ | Claude / Codex för Växeln, Codex / Claude för mallen | Cursors åtta köposter har mergad kod eller plan. Växeln #1071, #1076, #1074, #1084. Mallen #1072, #1077, #1080. #1086 är den mergade planen för det Cursor-specifika försöket. Backend för väntelista och meddelanden har egna Claude-reservationer med Codex som teknisk reserv i rolltabellen. [Tidigare kö](../KO.md) · [#1097](https://github.com/Carneteg/Project-Zeus/issues/1097) |
| Cursor Cloud som framtida kodarbetare | Claude / Codex för eventuell ny ägarbeställning och teknisk felsökning | Det öppna #891-planförslaget ligger i #1086. Aktuell bemanning ger ingen Cursor-uppgift. Historiskt bevis och gren ligger kvar. [#891](https://github.com/Carneteg/Project-Zeus/issues/891) · [#1086](https://github.com/Carneteg/Project-Zeus/pull/1086) |

Tidigare Cursor-reserv byts till Claude i åtta ännu aktiva Codex-rader: `kommandobryggan-hem-fyra-block-20261121`, `byggplan-jsonblock-20261123`, `codex-projektpr-orderfiler-20261125`, `codex-1096-rokprov`, `codex-moln-rokprov-publicering-20261125`, `codex-k2-mingle-omprov-20261125`, `codex-elpriskollen-forsta-order-20261125` och `codex-hem-kostnad-per-projekt-20261125`. Start för ett projekt följer gällande mandat och faktisk pausstatus. [Reservationsregister](../RESERVATIONER.json).

Codex äger det tidigare Cursor-området `docs/projekt/polymorphic/**`, med Claude som reserv. Tilldelningen av skrivområdet ändrar inte projektets paus eller mandat. K9 ligger hos Claude och C15 behåller vattenpiloten enligt #1276. Cursor-regeln följer ägarbeslutet och Kommandobryggans aktiva byggarkort läser bemanningen från byggplanen i deploybygget.

## Historiska PR och versioner

GitHubs paginerade lista gav 25 öppna PR i Project-Zeus vid avläsningen. Ingen hade `cursor/` som head, Cursor som författare eller Cursor-agentens PR-markering. Även de fem öppna PR:erna i Carneteg/Mingle saknade Cursor-träff. Separat åtkomst till privata produktrepon var okänd. Ingen uppgift kräver övertagande av en öppen Cursor-gren. [Öppna PR i Project-Zeus](https://github.com/Carneteg/Project-Zeus/pulls?q=is%3Apr+is%3Aopen).

Status bokförs mot GitHubs faktiska merge för #1036, #1072, #1080, #1084, #1086, #1087, #1095, #1105, #1128, #1129, #1132, #1144, #1148 och #1156. Samma sak gäller Claude-raderna #1163, #1166, #1168 och K3 #1174 med historisk Cursorreserv, samt Cursors mergade K9-klient #1154. Byggare, granskare, ursprungliga källor och grenprefix bevaras. För ett framtida produktarbete reserveras en ny uppgift på en egen Claude- eller Codex-gren enligt [gällande roller](../ROLLER.md).

## Val och kontroll

`BYGGPLAN.json` anger Claude och Codex som aktiva byggare. [Väljaren](../../../scripts/byggplan.py) använder listan både för standardutskriften och ett uttryckligt val, och validerar aktiv byggare och reserv på väntande och pågående rader. Avslutade rader behåller Cursor som historisk part. Äldre planer utan fältet kan läsas med den då gällande partlistan. Reservationsproven prövar gamla grenprefix och deras skrivgränser separat.

Provet den 11 december går före vid kapacitetskonflikt. Rapportera orsak, ansvarig och återgångstid för en avvikelse från 60/40, och ange om Zeus eller Claude/Codex drev varje leverans. [Byggplan](../BYGGPLAN.md) · [Leveransramverk](../LEVERANSRAMVERK.md).
