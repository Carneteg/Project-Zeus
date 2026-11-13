# #775: Claudes granskningsfynd rättade

Tobias direktorder: ”gör 775”. Codex bygger på befintlig designgren.
Bas main c2bce118 (#777/#779) är intagen oförändrad. Claudes
[review5886316369](https://github.com/Carneteg/Project-Zeus/pull/775#pullrequestreview-5886316369)
gäller 8dcb3d96, inte de senare ändringarna. Intern verifiering nedan är ingen
oberoende slutgranskning. Aktuell sluthead/CI och motpartsläsning kvitteras på PR:en.

| Fynd | Rättning | Bevis |
| --- | --- | --- |
| P2: ”Jag har kontrollerat” ritar Hem i Zeus-vyn | Ritar bara aktuell cockpit/Hem-rutt efter ägarens bekräftelse; ingen ny beställning skickas | MutationObserver i Chromium fångade Hem-flashen före rättning; samma prov är grönt efter |
| P2: Avancerat stängs efter skrivning | Befintlig detalj-/scrollåterställning används för yttre paneler; inre inställningar bevaras med stabilt data-inst även när rubrikens värde ändras; fokus återställs | Spara med ändrat belopp, sökning/fokus, modellåsborttagning och ångra genom riktiga mockade skrivflöden |
| P3: summary tappar Tab-plats | Native summary fokuseras direkt; bara icke-fokuserbara rubriker får tabindex=-1 | Genväg följd av Tab och Shift+Tab återkommer till summary |
| P3: sju extra läsningar | Gemensam lasHemBas läser katalog, scheman och nödstopp; cockpit läser inte Hems aktiva uppdrag, beställningar, tidslogg och veckotid | Browser räknar läsningar och saknar de tre historikkällorna; separat VM-prov låter basläsningen kasta och kräver att tidigare hemData inte blir null, medan aktuell källa visas okänd |
| P3: Beslutskön svår att hitta | Direktlänk under Mer på startsidan, fyrmenyn bevarad | En klickväg till #beslut provad i Chromium |
| P3: webbläsartest körs två gånger | Resorna är en mixin med en kanonisk TestCase i befintliga CI-modulen test_cockpit_live; inga CI-workflows ändras | Båda modulerna gav 33 körningar men bara 24 unika före rättning; upptäcktsprovet kräver nu exakt samma unika resor som den enda CI-ingången |

## Verifiering

- Fyra nya webbläsarprov var röda på tidigare kod och fångade respektive
  Hem-flash, stängd panel, tabindex=-1 och onödiga historikläsningar.
- 35/35 `sites-admin/test-v3-*.cjs` gröna.
- 38/38 Chromium-prov, inga överhoppade:
  `tests.test_cockpit_live tests.test_forenklad_brygga tests.test_mission_control tests.test_modellanslutningar_browser`.
  De ursprungliga resorna bevaras; fem nya scenarier tillkommer. Supabase är
  mockad; inga riktiga beställningar eller inställningsskrivningar görs.
- `tests.test_brygga_testupptackt` grönt, även med båda modulerna angivna.
- Ljust/mörkt tema och bredder 390,761,820,1000,1280 px ingår i layoutresan.
- Sex extra geometrikontroller i ljust/mörkt tema vid 761,820,1000 px visar
  ingen överlappning mellan rubriktext och topprad. Skärmbilder vid820 px är
  visuellt kontrollerade lokalt. Sex styrdokumentprov är också gröna.
- Byggda HTML-sidor genereras från källor/kontrakt. Versionsmarkören är
  2026-11-13-forenklad-granskningsfixar i SITE_BUILD och version.json.

Första lokala startförsöket saknade Playwrights nedladdade browser. Därefter
användes befintliga /usr/bin/chromium med ZEUS_WEBBLASARE_BINAR och
ZEUS_KRAV_WEBBLASARE=1; inga browserprov räknas som godkända från startfelet.

## Kvar före införande

Nya slutversionens CI och erforderliga Claude-läsning. Äldre ACK/CI flyttas
inte till nya headen. Ingen egen slut-ACK, merge eller publicering påstås här.
Inga egna kontrakt, SQL, rättigheter, mandat, budgetar, nycklar eller workflows
ändras. Chatt-/CI-kostnad okänd; inga betalda modell-API-prov.
