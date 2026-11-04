# Byggjournal O8: Mission Control-skin för hela v3 (#495)

**Vad som byggdes:**
- **Skinnet:** hela Kommandobryggan v3 har fått uttrycket i `docs/ux/mission-control/mc-skin.css` och skisserna F1/F2.
- **Mörkt tema:**
  - glasytor med blur på topp, meny, kort, mätkort, projektkort och inloggning;
  - bakgrundens två radiella glöd;
  - nivåfärgad aktivmarkering i menyn (moln, projekt eller Zeus som inset-kant);
  - mono-etiketter på mätkort, tabeller och chips.
- **Beslutskort i F2-stil:**
  - du-ton, du-kant och andnings-glow (`mcAndning`) så länge något väntar;
  - linjer för vid_ja och vid_nej i ok- respektive fel-färg;
  - tonade ja-knappar.
- **Ljust tema:** behåller sin platta karaktär, men får samma rörelse.
- **Cockpitens stil:** `03-cockpit.css` (O5 och O7) är invikt i det delade skinnet. Det finns inget dubbelt underhåll kvar.
- **Mindre rörelse:** `prefers-reduced-motion` stänger av all animation och alla övergångar globalt. Allt innehåll finns kvar.
- **Inget funktionellt är ändrat:** ingen JS, ingen markup, ingen RPC och ingen dataläsning.

**Filer:**
- `sites-admin/v3/src/css/00-tokens.css`: mörkt `--bg` blir `#07090f`, och nya tokens tillkommer:
  - glas: `--glas`, `--glas-2`, `--glas-kant`, `--glas-kant-2`;
  - toner: `--du-ton`, `--du-kant`, `--du-kant-2`, `--projekt-ton`, `--zeus-ton`, `--lada-bg`;
  - glow: `--glow-du`, `--glow-zeus`, `--glow-moln`, `--glow-projekt`;
  - rörelse: `--snabb`, `--normal`, `--andning`, `--glid`;
  - temaberoende: `--blur` och `--bg-glod`.
- `sites-admin/v3/src/css/04-mission-control.css`: ny fil med skinnet, där cockpiten utgör en egen sektion. `03-cockpit.css` är borttagen.
- `sites-admin/v3/src/layout.html`: `<style id="v3-mc">` laddas efter `02-komponenter`.
- Prov:
  - `sites-admin/test-v3-design.cjs` och `sites-admin/test-v3-cockpit.cjs` är utökade;
  - `tests/test_mission_control.py` är nytt;
  - `tests/test_cockpit_live.py` har fått en delad hjälpfunktion som skapar en sida med den fejkade Supabase-klienten.
- `.github/workflows/kontrakt.yml`: det nya webbläsarprovet körs i CI.
- `docs/ux/mission-control/paritet/`: skärmdumpar.
- `sites-admin/v3/index.html`: den byggda sidan.

**Beslut och varför:**
- **`--yta` förblir solid.** Den används som textfärg på fyllda etiketter, till exempel menyns antal och live-taggen. Glaset blev därför egna tokens, `--glas` och `--glas-2`.
- **`light-dark()` för färger, och tema-selektorer för resten.** `light-dark()` tar bara färger. Blur och bakgrundens glöd sätts därför i två tema-selektorer i tokenfilen: `@media (prefers-color-scheme:dark)` utan `data-theme=light`, och `data-theme=dark`.
  - I ljust tema är `--blur` `0px`. Glow är `transparent`, och glas-tokens är solida.
  - Glöd på arbetande cockpitnoder har höjden `calc(var(--blur)*.7)`, så den försvinner automatiskt i ljust tema.
- **Skinnet stilar produktionens klasser** och ändrar inga namn:
  - `.siffra` motsvarar mockupens `.mat`;
  - `.projektkort` motsvarar `.projkort`;
  - `.vid-ja` och `.vid-nej` motsvarar `.vidja` och `.vidnej`.
- **Beslutskortet behåller den fyra pixlar breda du-kanten från 02.** Designprovet kräver den, och den bär betydelsen "väntar på dig" även utan rörelse. F2:s ton, kant och andning ligger ovanpå.
- **Tre befintliga AA-fel rättades:** vit text på `--projekt` (ja-knappen), på `--fel` (farliga knappar) och på `--lank` (primärknappen). I mörkt tema klarade ingen av dem 4,5:1. Skinnet använder i stället ytans färg eller tonad bakgrund med färgad text.
- **Keyframes har en uppsättning med prefixet `mc`.** Cockpitens dubbletter är ihopslagna: `ring` blev `mcRing`, `in` blev `mcTona`, `blinka` blev `mcBlinkaStark` med opacitet .35 som i cockpit-mockupen, och mc-skin har `mcBlinka` med .4.
- **Chips bryter rad.** Versaler och spärrning gjorde långa etiketter två pixlar för breda på 390 px.
- **Count-up:** O8 lägger bara kroken `[data-mc-tal]` med tabulära siffror. Själva JS:en, cockpitens `ckRaknaUpp`, flyttas till en delad modul i O9 när Hem behöver den. Ordern tillåter ingen ny JS-logik här.

**Hur det provas:**
- **`node sites-admin/test-v3-design.cjs`** mäter kontrasten i båda temana:
  - Genomskinliga tokens slås ihop med `--bg` före mätningen.
  - De nya paren: text, dampad, du, Zeus, moln, projekt, fel, ok, varning och länk på glas; text och du på du-ton; projekt på projekt-ton och Zeus på Zeus-ton; ytans färg på projekt, moln, länk, ok och fel; text på lådan.
  - Provet kräver också:
    - att 04 laddas efter 02 och att ingen separat cockpit-stil finns;
    - ett globalt reduced-motion-block;
    - att skinnet saknar `color:#fff`;
    - att de tre AA-rättningarna finns kvar;
    - andning i du-färgen och vid-linjer i ok- och fel-färg;
    - blur bara i mörkt tema, och glas på kort, meny och topp.
- **Mutationer som fångas:**
  - utan det globala reduced-motion-blocket;
  - glas med opacitet .75, vilket ger 1,47:1;
  - `color:#fff` tillbaka på primärknappen;
  - vid-ja-linjen i fel färg.
- **`node sites-admin/test-v3-cockpit.cjs`** läser nu cockpitens keyframes ur 04 och kräver att 03 är borta.
- **`python3 -m unittest tests.test_mission_control tests.test_cockpit_live -v`** körs i Chromium med fejkad Supabase och prövar:
  - glas i mörkt tema och platt yta i ljust;
  - att väntande beslut andas;
  - att reduced-motion ger 0 animationer på Hem och i Beslutskön, med texten kvar;
  - att 390 px inte ger horisontell rullning;
  - att cockpitproven är oförändrat gröna.
  - Mutation: utan det globala blocket faller provet med "2 != 0".
- **Övrigt:** `node sites-admin/build.mjs --check` är grön, och alla `sites-admin/test-*.cjs` går igenom.

**Nästa del behöver veta (O9, #496):**
- **Nytt uttryck** läggs i `04-mission-control.css` och tokens, aldrig per vy. Per-vy-css är bara till för layout.
- **Count-up:** flytta `ckRaknaUpp` ur `60-cockpit.js` till en delad modul och använd `[data-mc-tal]`.
- **Detaljlådan:** cockpitens låda (`.cockpit-lada` och `.cockpit-bakgrund`) är mönstret för Beslutskön. Byt till ett delat klassnamn i stället för att kopiera.
- **`.mc-puls`** (med identitetsvarianter) och **`.mc-in`** finns redan för pulsprickar och rader som glider in.
- **Bygget:** ändra bara källfilerna under `v3/src` och bygg om med `node sites-admin/build.mjs`.
