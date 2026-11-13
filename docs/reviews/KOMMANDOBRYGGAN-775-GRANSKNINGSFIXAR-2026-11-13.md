# #775: Claudes granskningsfynd rättade

## Sen läsning efter vybyte — fortsatt rättning

Verifierat på sammansättningen:35/35 klientsviter och52/52 samlade prov
(45 Chromium-resor och7 Pythonkontroller), inga överhoppade. Bygg-/diffkontroll
gröna. Sena lyckade svarets skärpta regression föll före och passerar efter.

Main 9b45616 (#781/#783) kom in genom 08e1187. Claude pushade därefter
2e20d63: ruttvakt i Hems felväg och sekvens-/ruttvakt i både lyckad väg och
felväg för Beslutskön, samt regression i båda riktningarna. Codex hämtade
den versionen med fast-forward och bevarade rättningen och proven.

En kompletterande kontroll fann att ett **lyckat** sent Hem-svar fortfarande
kunde ändra den aktuella Beslutsköns verifierade antal. Den överordnade
rutthanteraren återställer till slut vykroppen, men menyantalet kunde bli 2
i stället för den nya vyns 1. Ett första test med oförändrat antal fångade
inte detta; det skärpta provet med ett annat antal föll på 2e20d63.
Hems lyckade väg har nu samma sekvens- och ruttvakt som dess felväg.
Regressionen för både sent fel och sent lyckat svar passerar i båda
riktningarna Hem/Beslutskö. Inget skrivflöde eller databas ändras.

Tobias "ta 775 sen" följdes efter att #725 fått en konkret, separat kandidat
men blockerats av taket på tre öppna agent-PR:er. Ny sluthead behöver egen
CI och faktisk slutläsning. Tidigare ACK gäller sin äldre version, och det
registrerade merge-ja behöver inte efterfrågas igen.

## Uppföljning efter ACK på fae75483

Claudes [granskning 5887013129](https://github.com/Carneteg/Project-Zeus/pull/775#pullrequestreview-5887013129)
godkände fae75483 med två P3-fynd. De är nu rättade med en gemensam
`satBeslutAntal(n|null)` i meny-/ruttmodulen. Zeus, Hem och Beslutskön
använder samma uppdatering av text, hidden, aria-label och title.
Verifierat noll döljs; okänt visas som `?` med texten ”Beslutsantal okänt”.
Även Hems och Beslutsköns felvägar använder det synliga okända läget.

Två Chromium-regressioner föll före rättningen: dolt okänt och felaktig
aria-label efter Cockpit → Hem med ändrat antal. De passerar efter rättning.
Proven täcker även Hem → Beslutskö med verifierat noll, läsfel i alla tre
vyerna och återhämtning från fel till noll med uppdaterad title/aria-label.
Loggarna före/efter finns i passets lokala arbetsmaterial; testerna finns i
`tests/test_forenklad_brygga.py` och samlas via den kanoniska testklassen.

Efter rättningen: 35/35 `sites-admin/test-v3-*.cjs` gröna. Den samlade
körningen av cockpit/design, Mission Control, modellanslutningar,
testupptäckt och styrdokument gav 50/50 gröna utan överhoppning
(43 Chromium-resor och 7 Pythonkontroller). Byggkontroll och diffkontroll
passerade. Webbläsaren använder mockad Supabase, inte produktionsdata.

Main 580225b har tagits in med merge-commit och v3/index.html byggts om.
Ingen egen SQL-, kontrakts-, workflow- eller behörighetsändring görs.
Ny exakt head kräver egen CI och Claudes omläsning. Tobias har uttryckligen
reserverat merge-ja i den senaste överlämningen; inget införande görs här.

## Tidigare rättningar (historik)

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
- 42/42 Chromium-prov, inga överhoppade:
  `tests.test_cockpit_live tests.test_forenklad_brygga tests.test_mission_control tests.test_modellanslutningar_browser`.
  De ursprungliga resorna bevaras; nio nya scenarier finns utöver de ursprungliga, inklusive två från det samtidiga passet. Supabase är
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

## Samtidigt pass och senaste fynd

Remote hann få a003a61 och80d99c88 medan detta pass byggde på en isolerad
arbetskopia. Första pushen av21f72ca avvisades som non-fast-forward. Ingen
force-push gjordes. Remote är intagen i en vanlig merge; dess båda nya
regressionsmetoder är bevarade och provade med den sammansatta klienten.
Den överlappande panelrättningen förenas med stabil inställningsidentitet,
scroll-/fokusåterställning och borttagning/ångra-proven i detta pass.

Två ytterligare konkreta fynd från den senaste automatiska granskningen har
verifierats självständigt och rättats på samma berörda ytor:

- Ett sent lyckat beställningssvar tömmer formuläret endast om titel, text och
  valda expertgranskningar fortfarande är samma råa utkast som skickades.
  Ett nytt utkast som skrivits under anropet bevaras vid omritningen.
- Cockpit uppdaterar menyns beslutsantal från den redan lästa kön. Vid läsfel
  döljs antalet och märks okänt, i stället för att visas som0 eller gammalt.

Båda regressionerna är röda på21f72ca före dessa rättningar och gröna på
sammansättningen. Provet inväntar synligt resultat och en bildruta, inte byte
av formulärnod: cockpitens patchning får återanvända samma DOM-nod.

Den fulla sammansatta provningen gav35/35 v3-klientsviter,42/42 Chromium-prov
och7/7 Python-prov (testupptäckt och styrdokument), inga browserprov hoppade.
Gamla gröna CI-/review-kvitton flyttas inte till den nya slutversionen.

## Kvar före införande

Nya slutversionens CI och erforderliga Claude-läsning. Äldre ACK/CI flyttas
inte till nya headen. Ingen egen slut-ACK, merge eller publicering påstås här.
Inga egna kontrakt, SQL, rättigheter, mandat, budgetar, nycklar eller workflows
ändras. Chatt-/CI-kostnad okänd; inga betalda modell-API-prov.
