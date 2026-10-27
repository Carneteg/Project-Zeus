# Kain avvecklat — ägarbeslut 2026-10-27

Kain avvecklas eftersom nyttan inte motiverar drift-, säkerhets- och
integrationskostnaden. Paket B stängdes utan merge och får inte installeras.

## Tas bort

- hostpoller, runner, OpenClaw/Kimi-swarm-adaptrar och systemd-enhet;
- `kain-gateway` och dess webbläsar-/driftpanel;
- aktiva Kain-RPC:er, token-, kö-, puls-, kostnads- och replaytabeller;
- Kain som separat exekverare i provider- och governancekontrakt;
- tester och dokumentation vars enda syfte var Kain.

## Behålls eftersom det skapar värde för Zeus

- den gemensamma budgetmotorn och konservativ hantering av okänd kostnad;
- Växelns idempotens-, replay- och verifieringsprinciper där de är generiska;
- V5:s molnbygge, nu frikopplat från Kain som installationskrav;
- historiska migrationer 149–168, eftersom applicerad databashistorik aldrig
  skrivs om. Migration 169 avvecklar objekten framåt.

Migration 169 vägrar köras om Kain har icke-terminalt arbete, eftersom SQL inte
kan bevisa att en redan startad värdprocess har stoppats. Efter verifierat
värdstopp och avslutade/avstämda jobb arkiveras Kains privata tabellpayload i den generiska, ägarspärrade
`zeus_executor_retirement_archive`. Därefter tas Kain-tabeller och RPC:er bort.
På installationer med styrkontrakt 163 måste även den generiska uppdragskön vara
tömd under bytet till governance v2. Terminal v1-historik ändras inte; nya
uppdrag binds till v2, och interna hjälpfunktioner/självtester binds om till exakt
samma granskade version och SHA. Hela kontroll-, arkiv- och borttagningsförloppet
körs i en transaktion med skrivlås på producenttabellerna. Ett terminalt v1-uppdrag
kan avfärdas men inte återöppnas under v2.
En central reservation med okänd kostnad förblir `okand_kostnad`; ett äldre
artefaktvärde på noll normaliseras till `NULL` och kan senare stämmas av genom
Zeus generiska ägar-RPC. Arkivets taskbindning gör att ett senare verifierat
ägarbelopp, inklusive exakt noll, bokförs explicit. Ingen kostnad trollas till noll bara för att
exekveraren pensioneras.

Repoändringen avinstallerar inte automatiskt en redan installerad hosttjänst
eller en redan driftsatt Edge Function. Dessa två driftåtgärder ska verifieras
separat innan avvecklingen räknas som komplett i produktion.
