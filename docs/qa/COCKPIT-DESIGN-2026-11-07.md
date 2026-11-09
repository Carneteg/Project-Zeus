# Cockpit: designstudie 02, 2026-11-07

Ägarens referens är den godkända mockupen i chatten 2026-11-07. #623 rättade den gemensamma arbetsbilden men levererade inte hela det visuella skalet. Denna ändring kompletterar skal, navigation och layout.

## Leverans

- Fyra primära val: Cockpit, Projekt, Beslut, Ekonomi. Zeus separat. Alla tidigare rutter nås via kontextmenyer.
- Ny typografi, färger, proportioner, logotyp, toppfält, sidfot och Fråga Zeus-ingång. Ljust/mörkt tema bevarar användarens val.
- Kartpanel med flikar, rörelse, zoom 80–140 procent och statusförklaring. Prioriterat beslut och länk till återstående beslut. Händelser och Runt hörnet till höger. Följ arbetet direkt under kartan.
- Verkliga leverantörer och uppdrag behålls. Mockupens exempeldata, simulerade signal och provlägesknappar ingår inte.
- Ingen ny pausfunktion simuleras: toppfältet leder till befintlig körstatus och stoppkontroll.
- Gammal eller saknad källa varnas. Fokus bevaras vid verktygsomritning och återförs till synlig utlösare efter dialog. Dialogernas Tab och Escape fungerar.

## Verifiering

Lokala klientprov och byggkontroll körs mot genererad v3/index.html. Nya regressioner ligger i test-v3-designskal.cjs och körs även genom befintligt test-v3-design.cjs i CI. De omfattar alla 23 rutter, temaväxling, färgkontrast, zoom, stale/null-källor och dialogfokus inklusive dolda dubbletter. Befintliga cockpitprov täcker gemensam arbetsbild och mutationsskydd.

Manuellt webbläsarprov med isolerade fixtures: desktop 1349 och 1712 px, mobil 390 px, agent-/projektflik, karta, arbetskort, detaljlåda, planeringsdialog, Escape, Tab/Shift+Tab, zoom och sparad rörelseinställning. Temaväxling kontrollerad. Produktionsdata eller verkliga beslut ändrades inte i proven.

CI, oberoende granskning på exakt slutcommit och publiceringskvitto redovisas i PR. Detta dokument är inte ett driftsättningskvitto. Skarpa köp, budgetändringar, stopp och projektmutationer ingår inte i det manuella produktionsprovet.

## Ansvar

Codex: samordning och cockpit. Separata Codex-agenter: skal/navigation, regressioner respektive oberoende granskning. Claude informerades genom samordningsärende #143 men byggde inte denna ändring. Inga betalda externa modellanrop startades för testdata; tjänste- och chattkostnad är okänd.
