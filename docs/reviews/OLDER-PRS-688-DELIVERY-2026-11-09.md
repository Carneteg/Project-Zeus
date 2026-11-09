# Avgränsad leverans från äldre PR:er under #688

Ägaren beställde att lösa #652:s revisionsincident, djupgranska och rätta äldre PR:er samt orsakerna till 403/404.
Bas `f6165a59886bbd29c674cf8e792c247d0623a400`. Sammanfogningen bevarar de tre nya källheads som commitföräldrar:

| PR | Inkluderat head | Faktiskt delmål |
| --- | --- | --- |
| #649 | `c83772c90c10ebe7f6b04c695df6de8d8fde8d53` | Aktiva rollpekare enligt senare ägarbeslut/#681, exakt bevarad #662-historik och revisionsunderlag |
| #567 | `31cc00704aaa9307cc7746dba9bd6d19d4e781b7` | Fast repoavgränsad apptoken i den befintliga manuella publiceringsvägen; återkallningsförsök även vid fel |
| #559 | `7081196e4d7b035e766ed7a103d4842249abcd05` | Enbart passiv strikt licensrestparser och tester; ingen discovery, 238, budgettrigger eller workflow |

Varje befintlig käll-PR är uppdaterad med slutligt scope och en normal sammanfogning av main utan force-push. #559 har uttryckligen reducerats till ett säkerhetsdelmål; hela Scout är inte levererad. De äldre ursprungliga heads bevaras i respektive historik.

## Granskning och prov

#649: 156 befintliga kontrakt-/styrdokument-/governance-/mergevaktprov gröna. Separat intern granskning bekräftade bevarad #681 och att arkivfilen från #662 är byteexakt mot `120ce182`, med main som prefix plus 58 rader.

#567: 965 cloudprov och 1106 Pythonprov (10 skip) gröna före sammanfogning. Separat intern granskning körde själv 36 relevanta prov. Minimal token har endast contents:write/metadata:read på exakt Project-Zeus; importvägen 240 samt main, nonce, attempt, databindning och create-only referensskydd består. Misslyckat återkallande varnas utan token; faktisk återkallning garanteras inte. Ingen verklig tokenutgivning eller publicering påstås verifierad.

#559: ursprungligt Qodo High och ytterligare okända copyrightvillkor reproducerades före rättning. Efter strikt fullmatch mot separat betrodda expected_holders och omatchbar restmarkör vid okänd metadata passerar 14 tester och separat negativrepro. NOTICE har motsvarande strikta kontroll. Detta är ett restprov efter separat licensidentifiering, inget självständigt kopieringsmandat.

Alla dessa granskningar är interna. Inget nytt modell-API eller oberoende leverantörs-ACK påstås. Den sammanfogade kandidatens egna lokala prov och fyra obligatoriska exakt-head-CI redovisas på integrations-PR:en före merge; käll-PR:ernas äldre gröna jobb ersätter dem inte.

## Avgränsade återstående blockerare

#652: ett nytt nutida avvikelsebeslut finns i ordinarie Zeus-kö. Incidenten är fortsatt öppen och inget historiskt ja skapas. [Beslutsunderlag](REVISION-652-ATGARDSUNDERLAG-2026-11-09.md).

#562 ingår inte. Ett verkligt nyckelfritt Actions-prov på `478bda9bfb4c8dc8c7817510c63d9cc394077a68`, run 42641538395, stoppade före Qodo eftersom `api.ng.command.qodo.ai` inte kunde slås upp. Det integritetskontrollerade låsta paketet 0.36.0 anger just denna produktionsvärd; ingen annan värd gissas in i tillåtelselistan. Lokal DNS misslyckades även för kontrollvärdar och bevisar därför inte NXDOMAIN. DNS-diagnos på riktig runner förbereds separat. Node kan fortfarande tolka PR-JavaScript och Qodos nyckel finns i dess egen process: credentialseparation och detta säkerhetskrav är High/aktiveringsblockerare. Pilotflagga, nycklar och produktion är orörda; säkerhetskravet är inte klart.

Vercel: Gitintegrationen har tidigare rapporterat slutförda sites-admin-byggen. Färska API-läsningar ser teamet men inga kända projekt/deployments, även med rätt namn/ID/teamscope; deploymentlistan nekas uttryckligen. Shellens 403 kommer från Envoy vid CONNECT före origin. Integrationernas accountlista gav också tomt resultat, men inget svar identifierar exakt saknad grant. Ingen SSO-, reconnect- eller grantändring påstås lösa det utan verifiering. [Detaljer och request-ID:n](VERCEL-ACCESS-DIAGNOSIS-2026-11-09.md).

De övriga äldre PR:erna har sina faktiska fel och minsta fortsättning i [djupavstämningen](OLDER-PRS-688-2026-11-09.md). #645:s generella obligatoriska granskararkitektur och #662:s gamla rolltvång är ersatta av #681; deras disposition får inte ta bort kvarvarande användbar kod eller historik.

Ingen migration, publikationskörning, budget-, credential-, scope- eller produktionsinställning ändras av sammanfogningen. #659:s pilotordning kvarstår.
