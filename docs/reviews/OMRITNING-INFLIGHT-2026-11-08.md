# Omritning: senaste användarläge under väntande svar

Tobias direktuppdrag 2026-11-08: ”instämmer, rätta detta”, efter granskningen av #533.
Bas: main `76436fac2e8541b0fa7fdc41b69d0f597b192432`.
Byggare och ensam skrivägare: OpenAI Codex. Samordning i #143, kommentar 6721978546
och kompletteringen 6722076173. Ingen migration eller backendändring.

## Problem och rättning

Routern kopierade kortens open-värden och scrollposition när en hämtning började.
En ändring under nätväntan skrevs därför över när svaret kom. Isolerat reproducerat:
nyöppnat/stängt kort förlorades och scroll 850 återställdes till 420.

Den nya routern håller referenser till de ursprungliga details-noderna och läser deras
senaste open-värden, även när de tagits bort av omritningen. Scroll följs under väntan
endast medan den ursprungliga vyns rot finns kvar och samma vy/generation visas.
Renderarens scroll-klämning efter att roten bytts ut ändrar inte användarpositionen.
Lyssnaren tas bort före återställning, vid fel, synkront undantag och vybyte.
Ett dubbelt omritningsanrop delar samma pågående hämtning och lyssnare.

## Verifiering

- Ny funktionell regression först röd på oförändrad router: senaste öppning/stängning förlorades.
- Riktat omritningsprov nu grönt: öppning, stängning, senaste observerade scroll, full DOM-ersättning
  följd av programorsakad scroll-reset före svar, delvis omritning, dubbelt anrop och städning.
- Alla 32 befintliga test-v3-filer gröna lokalt. Navigationsprovet kör nu också omritningsprovet,
  så att det ingår i ordinarie CI utan workflowändring.
- Båda sidorna byggda med ordinarie build.mjs och --check grönt. Den gamla sidans blob är
  oförändrad `24dd8dcfacb59a90063f3cbed3aabb157c00b5a5`; bara v3-sidan ingår i ändringen.
- Ett nytt Chrome-prov i tests/test_mission_control.py använder den byggda sidan, native
  summary-klick och scroll med ett fördröjt svar. Supabase är fejkad och produktionen nås inte.
  Testfilen körs redan med Chrome i befintlig CI. Lokal browserinstallation misslyckades med
  ofullständig nedladdnings-ZIP; ett faktiskt CI-browserresultat krävs fortfarande.
- Separat OpenAI Codex-instans granskade source/test/generated-bytes utan blockerare och körde
  klientproven själv. Detta är inte en Claude-ACK eller ett produktionskvitto. Sluthead och
  CI/oberoende slutgranskning dokumenteras på PR:en.

## Praktisk gräns och leveransläge

Scroll måste ha observerats genom webbläsarens scroll-event före DOM-ersättningen.
Ett scroll-event som ännu inte levererats kan inte återläsas ur den borttagna layouten.
Kortens läge kräver inget levererat toggle-event eftersom nodernas aktuella open läses direkt.

Den tidigare sessionens liveprov visade fungerande normalflöde i den gamla driftsatta koden;
det är inte ett liveprov av denna rättning. Här redovisas byggd och lokalt provad kod.
Merge, obligatorisk exakt-head-granskning och slutlig UI-verifiering efter publicering återstår.
Inga nya modell-API-anrop. Codex-/CI-/granskningskostnad är okänd.
