# Byggjournal O7c: cockpitens modal återkommer inte efter vybyte (#506)

**Symptom i drift:** cockpitens auktoritetsmodal kom tillbaka trots att ägaren hade svarat eller lämnat vyn. Valen i den upplevdes som att de inte gjorde något.

**Reproducerat i Chromium först.** Det nya provet `test_auktoritetsmodal_hela_flodet` i `tests/test_cockpit_live.py` föll på main (`fef1bfe`) med "minnesbilden visar varken modal eller öppen låda vid återkomst: ['modal', 'lada']".

**Rotorsaker (bekräftade):**
1. **Tillståndet överlevde vybytet.** `ckLive.modal` och `ckLive.lada` levde kvar efter navigation. Länkarna "Höj budgettak" (`#ekonomi`), "Byt modell" och "Öppna Styrning för att stoppa" (`#projekt/<id>/styrning`) är vanliga länkar, och inget rensade tillståndet. Vid återkomst ritades modalen igen.
2. **Minnesbilden innehöll modalen.** Routerns `VY_MINNE` (i `10-rutter.js`) sparar cockpitens HTML vid varje läsning. Med modalen öppen innehöll bilden modalen, och den visades direkt vid återkomst.
3. **Sena läsningar skrev över andra vyer.** `vyCockpit` skrev i `#vy` utan att kontrollera aktuell rutt. En cockpitläsning som blev klar efter ett vybyte kunde rita cockpiten, med modalen, över den nya vyn.

**"Klicken gör inget": ingen egen orsak hittad.** Provet visar att klick mitt på varje knapp i modalen träffar knappen och att inget ligger över den. "Planera nästa steg" byter till riktningsformuläret, och Avbryt stänger. Symptomet förklaras troligen av punkt 1–3: modalen ritades igen och såg ut som om ingenting hade hänt.

**Rättning i `60-cockpit.js`:**
- **`ckLamnaOverlager()`** stänger modal och låda. Var någon av dem öppen tas också minnesbilden `cockpit|` bort, och cockpiten ritas om medan den fortfarande är aktuell.
  - Den anropas vid klick på en länk i modalen eller lådan, före navigeringen.
  - Den anropas också vid `hashchange` bort från cockpiten, till exempel bakåt, via menyn eller en länk i lådan.
- **`vyCockpit`** avbryter efter läsningarna om aktuell rutt inte längre är cockpiten.

**Prov:**
- **Webbläsarprovet** går igenom hela flödet:
  - öppna auktoritet och kontrollera att klicken når knapparna;
  - byt till riktning och stäng;
  - kontrollera att modalen inte kommer tillbaka vid nästa läsning;
  - öppna igen, låt en läsning spara minnesbilden och följ länken till Ekonomi;
  - kontrollera att ingen sen läsning ritar över;
  - gå tillbaka och kontrollera med en MutationObserver att varken modal eller låda syns i något ögonblick, varken direkt eller efter läsningen.
- **vm-provet** `sites-admin/test-v3-cockpit.cjs` fångar nu riktiga lyssnare och prövar:
  - att en länk stänger modal och låda och tar bort minnesbilden;
  - att `hashchange` bort stänger;
  - att `hashchange` till cockpiten inte rör en öppen modal;
  - att en sen läsning inte skriver över Ekonomi.
- **Mutationer som fångas:**
  - utan länkrensning;
  - utan `hashchange`;
  - utan rensning av minnesbilden, vilket fångas i både vm-provet och webbläsaren;
  - utan ruttvakt;
  - utan omritning vid länk.
- **Övrigt:** `node sites-admin/build.mjs --check` är grön, alla `sites-admin/test-*.cjs` går igenom, och `tests.test_cockpit_live`, `tests.test_mission_control` och `tests.test_resa_ide` är gröna.

**Nästa del behöver veta:**
- **Nytt överlager i cockpiten:** lägg tillståndet i `ckLive` och låt `ckLamnaOverlager()` nollställa det.
- **Andra vyer med egna modaler** har samma problem med `VY_MINNE`. Rensa minnesbilden när överlagret stängs vid vybyte.
