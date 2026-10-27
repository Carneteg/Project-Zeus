# Växel: providerkonformitet, paket C

Datum: 2026-10-27  
Bas: `main@aae58ed7998317e8c5eedb7f2d7dede4556a8f34`  
Ägare: Codex/root

## Resultat

Paketet återanvänder endast beteendekrav från den låsta OpenBot-referensen.
Ingen OpenBot-kod, desktop-runtime, kontohantering, updater eller andra
kontrollplanekomponenter kopieras. PolyForm Noncommercial-referensen förblir
studieunderlag; implementationen är skriven från Zeus egna kontrakt och
befintliga Växel-invarianter.

Registerposten förblir konservativt `watch`/`reference_only`: arkivet saknar
verifierad upstream-commit och får därför inte marknadsföras som adopterad
integration. Målfilerna och testbevisen registreras bara som spårbarhet för den
oberoende clean-room-implementationen.

`normalizeProviderUsage` gör räknarmodellen uttrycklig:

- `per_call` bokför exakt det aktuella anropets verifierade heltalsräknare;
- `cumulative` kräver en stabil session och en tidigare verifierad checkpoint;
- saknad/fel session, minskande räknare, fraktioner, negativa eller icke-finit
  usage stoppas fail-closed;
- bara deltat från en kumulativ återupptagning får påverka kostnaden;
- nuvarande stateless HTTP-adaptrar använder uttryckligen `per_call`.

## Clean-room-matris

| Fall | Bevis | Förväntat utfall |
|---|---|---|
| Start, per anrop | `vaxel_test.ts` | Usage accepteras utan session. |
| Start, kumulativ | `vaxel_test.ts` | Session och första checkpoint binds. |
| Återupptagning | `vaxel_test.ts` | Endast ökningen sedan checkpoint bokförs. |
| Saknad session | `vaxel_test.ts` | `session_missing`; ingen kostnad beräknas. |
| Fel session | `vaxel_test.ts` | `session_mismatch`; checkpoint blandas inte. |
| Räknarregression | `vaxel_test.ts` | `usage_regressed`; fail-closed. |
| Okänd/felaktig usage | `vaxel_test.ts`, `vaxel-accounting.test.mjs` | Reservationen behålls; inget nollkvitto. |
| Osäker transport | `vaxel-accounting.test.mjs` | Exakt ett providerförsök; ingen fallback; reservationen behålls. |

## Verifiering

- `node --test tests/vaxel-accounting.test.mjs`: 61/61 gröna.
- Direkt Node-prov av kumulativ start/resume, saknad session och regression:
  grönt.
- Deno saknas i den tillfälliga lokala miljön. GitHub CI måste därför köra
  hela Deno-sviten på exakt sluthead före merge.

## Gränser och effekt

Ingen SQL, migration, Edge-deploy, nyckelläsning, routingändring,
modelltrafik eller produktionseffekt ingår. Extern providerkostnad är 0 kr;
CI-plattformskostnad är okänd. Paketet ger inget mandat att införa stateful
provider-sessioner; en sådan adapter kräver fortsatt separat kontrakt, PR och
driftgranskning.
