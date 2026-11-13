# Kommandobryggan

Ägarens adminyta. Den publiceras av Vercel från main till
`https://project-zeus-sites-admin.vercel.app` och ägs av Claude sedan
2026-10-18.

## Redigera aldrig `index.html` direkt

`index.html` byggs från `src/` och `contracts/`:

```
node sites-admin/build.mjs          # bygger index.html
node sites-admin/build.mjs --check  # CI: fel om index.html inte är aktuell
```

| Fil | Innehåll |
|---|---|
| `src/layout.html` | All markering och sidans `<head>`, med platshållare för stilar och skript |
| `src/css/NN-*.css` | Ett stilblock per fil, i samma ordning och med samma `id` som förut |
| `src/js/NN-*.js` | Modulskriptet, ett avsnitt per fil. Filerna sätts ihop i namnordning till **ett** modulskript och delar därför scope; ordningen spelar roll. |

- **Scheman kommer från kontrakten.** Sidans inbäddade JSON-scheman skrivs
  som `@contract("rpc/zeus_x.args.schema.json")`, och bygget fyller i
  kontraktsfilen. Ändras ett kontrakt måste sidan byggas om, annars blir CI
  rött. Kopiorna kan därför inte glida isär.
- **Förberedda projektimporter:** `@projektimport("mingle")` bäddar in
  bara `namn`, `repo` och `skyddade_sokvagar` (ett skydd för plan- och
  ordervakterna) ur `docs/projekt/import/mingle.import.json`
  (Portföljens Importera projekt i v3, `v3/src/js/49c-projektimport.js`); resten
  är generiskt i sidan. Sidan är en statisk fil, så inget om projektens innehåll
  får finnas i den; `test-v3-projektimport.cjs` prövar det och kontraktet.
- **Nytt avsnitt:** en ny fil i `src/js/` med ett nummer som ger rätt plats
  i ordningen. Behåll avsnittsmarkörerna (`// ---------- Namn ----------`),
  eftersom testerna läser avsnitten ur den byggda sidan.
- **Tester:**
  - `node sites-admin/test-keys.cjs`, som också kör `test-ideas.cjs` och
    `test-outreach.cjs`;
  - `node tests/test_dashboard.mjs sites-admin/index.html`;
  - Python-kontraktstesterna i `tests/test_contracts.py`.
  - användarresan i en riktig webbläsare, `tests/test_resa_ide.py`
    (Playwright och Chromium, Supabase fejkad i testet): inloggning,
    uppladdning, analys, godkännande, och avslag som hamnar i Arkiv. I CI
    körs den med `ZEUS_KRAV_WEBBLASARE=1` så att den aldrig hoppas över.
    Byts ett id eller en knapp i idéflödet måste testet följa med.
- **v3:s webbläsarresor:** `python -m unittest tests.test_cockpit_live -v` kör både
  cockpitens live-prov och `ForenkladBrygga`. `tests/test_forenklad_brygga.py`
  innehåller resornas mixin, som samlas in bara genom den kanoniska klassen i
  `test_cockpit_live`. Ange `tests.test_cockpit_live.ForenkladBrygga` för bara
  den förenklade bryggan. `tests/test_brygga_testupptackt.py` kontrollerar att
  resorna körs exakt en gång även när båda modulerna anges. Inga produktionsanrop.
- **Version:** höj `SITE_BUILD` i `src/js/14-navigation.js` och `version.json`
  tillsammans vid varje publicerad ändring.

## Cockpitens arbetsbild (2026-11-07)

`59e-cockpit-arbete.js` sammanför uppdrag, körningar, egna händelser och faktiskt
genomförda modellanrop. `60-cockpit.js` och `60a-cockpit-folja.js` använder samma
objekt för centrum, leverantörer, projekt och arbetskort. `05-cockpit-arbete.css`
styr den godkända nodkartans uttryck och sparade rörelseval.

Cockpit läses var fjärde sekund; övriga vyer var tjugonde. Källornas faktiska
rapportering kan vara långsammare. Uppdragets signal får vara högst tio minuter
gammal; läsunderlag högst sextio sekunder. Worker-heartbeat bevisar aldrig
aktivitet. Gränserna 200 aktuella uppdrag/körningar och 1 000 händelser ger
"ofullständigt urval", inte ett falskt exakt totalantal. Modellanrop läses även
riktat för visade uppdrag, efter uppdateringstid, med högst 1 000 rader. Vid
ofullständig händelsetäckning saknar icke-avslutade uppdrag bekräftad aktivitet.
Även avslutade byggorder läses för de visade uppdragens nästa planerade steg.
Uppdragsdetaljen visar rapporterad kostnad eller okänd. GitHub-korten behåller
sin separat märkta tiominuterskälla under Fler detaljer.

`test-v3-cockpit.cjs` kör även `test-v3-cockpit-arbete.cjs`. Browserproven finns i
`tests/test_cockpit_live.py`. Ingen databasändring eller betalt modellanrop ingår.
