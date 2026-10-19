# TikTok-research, paket 2 (2026-10-18)

**Källa:** ChatGPT har gått igenom hela den tillgängliga Gillar-listan i
Tobias TikTok, totalt 636 unika poster efter den tidigare rensningen på 31.
Claude har jämfört fynden med Zeus som det ser ut på main.

- Inventeringen bygger på beskrivningar och länkar. Videornas ljud är inte
  transkriberat.
- Kandidater utan tillräcklig text har status "oklart" och behandlas inte
  som verifierade.
- Privata klipp (nöje, hälsa, mat) är inte med.

Paketet är ett tillägg till [paket 1](2026-10-18-tiktok.md).

**Det här är research, inte ett mandat.**
- Inget är installerat, inga konton är skapade och inga anrop är gjorda.
- Ingen vinst i kronor och ingen tokenbesparing är belagd av klippen.
- Flera klipp från 2023–2025 visar funktioner som Zeus redan har.

**Så läses dokumentet.** Varje spår har tre nivåer, och de hålls isär:
- **Primärkälla:** det ChatGPT verifierade i den officiella källan. Claude
  har inte läst de källorna i det här passet.
- **TikTok-påstående:** vad videon säger, utan belägg.
- **Zeus i dag och rekommendation:** Claudes jämförelse mot repot.

## A. n8n-mönster och arbetsflödesbibliotek

Metodnyttan är hög och implementationsnyttan medel.

- **TikTok:**
  - https://www.tiktok.com/@nathanhodgson.ai/video/7580082885370105110
  - https://www.tiktok.com/@stephengpope/video/7495110393480727850
  - https://www.tiktok.com/@stephengpope/video/7501359036789574955
  - https://www.tiktok.com/@chase_ai_/video/7478860692779666734
- **Primärkällor:**
  - https://n8n.io/workflows/
  - https://docs.n8n.io/advanced-ai/human-in-the-loop-tools/
  - https://docs.n8n.io/flow-logic/error-handling/

  Det officiella biblioteket innehåller arbetsflöden. Videornas
  tredjepartsbibliotek och siffran 7 000 är inte verifierade.
- **Mönstret:** avgränsad trigger, agent med tillåtna verktyg, kontroll av
  åtgärdens parametrar, ett arbetsflöde för utfall och fel, och en spårbar
  körning.
- **Zeus i dag:** varje del av mönstret finns redan, se tabellen.

  | Del av mönstret | Hur Zeus gör det i dag |
  |---|---|
  | Felkö och kontrollerade omförsök | 042: `forsok`, `nasta_forsok_at`, `i_felko`, och inställningarna `exekverare.omforsok*`. |
  | Människan i loopen, bunden till åtgärdens parametrar | 095: `atgard_hash` är åtgärd plus argument, med `deadline`. Efter den räknas frågan som nej, och beslutet består en omstart. |
  | Explicit utfall per steg | `zeus_utfall` (103), stegkontroller (101), eskaleringar (061) och leveransrapport (063). |
  | Spårbar körning | `zeus_vaxel_log`, tidsloggen, inställningsloggen och utfallen. |

- **Rekommendation:** ingen ny plattform och inget nytt bygge.
  - Ingen faktisk lucka hittades.
  - Klippet om vektorlagring är inspiration till minne grundat på källor.
    Det belägger inte att Zeus behöver en ny databas.
  - En gratis mall betyder inte gratis drift.

## B. Återbruk av eget innehåll med OpusClip

Affärsnyttan för projektens marknadsföring är hög. Arbetet och
svårigheten är medel.

- **TikTok:** https://www.tiktok.com/@sebastienjefferies/video/7227486198388821275
- **Primärkällor:**
  - https://help.opus.pro/docs/article/how-do-i-delete-my-customer-data
    (avsnittet "Introduction to OpusClip");
  - https://help.opus.pro/api-reference/overview.

  Verifierat: lång video blir korta klipp, format och text kan justeras,
  det finns ett publiceringssteg och det finns API-dokumentation. Exakt
  behörighet och pris för API:t är inte kontrollerade.
- **Zeus i dag:**
  - Det finns ingen klippning av video.
  - Mätningen finns redan:
    - besök och köpklick med UTM, utan cookies (091);
    - försäljning via Stripe (083);
    - utskick (079).
  - Projekt av typen `marknad` finns.
- **Möjligt flöde:**
  1. egen demo eller guide;
  2. förslag på klipp;
  3. granskning;
  4. godkänd publicering;
  5. UTM och konvertering;
  6. kostnad per kund.
- **Mått:** antal godkända klipp, arbetstid och konvertering. Lova inte
  "10 eller 30 säljande klipp".
- **Rekommendation:** en pilot först när ett godkänt projekt har eget
  videomaterial. Före eventuell integration ska API:ts behörighet, pris
  och licens för publicerade klipp kontrolleras.

## C. Designreferens före kod: Stitch, Lovable och GitHub

Nyttan är medel till hög, arbetet lågt till medel.

- **TikTok:**
  - https://www.tiktok.com/@marcinteodoru/video/7549676196376628511
  - https://www.tiktok.com/@mattpaige68/video/7502154710674066734
  - https://www.tiktok.com/@mattpaige68/video/7495133331873369386
- **Primärkälla för Stitch:**
  https://developers.googleblog.com/stitch-a-new-way-to-design-uis/
  - Verifierat: text eller bild blir varianter av gränssnitt, som kan bli
    frontend-kod eller Figma.
  - Synkningen i Lovable är inte verifierad mot dess aktuella
    dokumentation.
- **Zeus i dag:**
  - Kommandobryggans vyer har skisser (`docs/specs/mockups/`).
  - Projektens sajter granskas visuellt på desktop och mobil (`visuell.py`).
  - Byggets godkännande binder omfattning och budget (057).
  - **Delvis lucka:** det finns ingen låst designreferens med
    acceptanskriterier för ett projekts sajt *innan* bygget. Visuell
    granskning görs bara efteråt.
- **Rekommendation:**
  - Lägg designreferensen (bild eller skiss) och acceptanskriterierna i
    byggets godkännande, så att granskningen jämför mot dem.
  - Ett repo är fortfarande källan, och den befintliga Vercel-adressen
    gäller.
  - Detta är inget skäl att flytta Kommandobryggan, och inget verktyg
    behövs för att låsa referensen.

## D. Dokumentera driften med Tango

Nyttan är medel. Arbetet och svårigheten är låga.

- **TikTok:** https://www.tiktok.com/@brandnat/video/7281245460055051528
- **Primärkälla:** https://www.tango.ai/. Arbetsflöden kan bli stegvisa
  guider.
- **Zeus i dag:**
  - Det finns guider: `docs/projekt/ATERSTALLNING_OCH_DRIFTSTATUS.md`,
    `docs/projekt/INSTALLATION.md`, `docs/utskick/INSTALLATION.md` och
    `docs/cloud/`.
  - Det finns driftbevis: `zeus_driftstatus()`, självtestloggen och
    `STATUS.json`.
  - Det som saknas är skärmbilder i guiderna för ägarens egna steg, till
    exempel att spara en nyckel eller sätta ett tak.
- **Rekommendation:** inget nytt verktyg och ingen extension. Guiderna
  kan få skärmbilder när en vy ändras, eftersom Kommandobryggans
  klienttester redan renderar vyerna. Jämför med befintliga driftbevis
  först.

## E. Mobilappar, bara om ett godkänt projekt kräver en native-app

Nyttan är villkorad (medel) och arbetet stort.

- **TikTok:** https://www.tiktok.com/@kitteves.fantasy/video/7605700592366914836
  (nämner Natively.dev).
- **Primärkällor:** https://natively.dev/create och
  https://natively.dev/pricing visar namnet Newly, samt export av
  källkoden till GitHub.
- **Att räkna med:** bygge för appbutikerna, granskning hos butikerna,
  publiceringskonton, kostnader och underhåll. En app blir inte billigare
  än webben av sig själv. Leverantörens marknadslöften är inte testade.
- Videorna om Rork, Emergent, Firebase och Replit visar alternativ som
  överlappar Zeus stack. De är inte fyra nya beroenden.
- **Rekommendation:** ingen åtgärd. Frågan tas upp när ett projekt
  uttryckligen behöver en native-app.

## F. Rapportering och data

Nyttan är medel.

- **Julius:**
  - TikTok: https://www.tiktok.com/@adam.digital/video/7298339181527371015
  - Primärkälla: https://julius.ai/
- **Rows:**
  - TikTok: https://www.tiktok.com/@aidailyinsights/video/7244993755080641794
  - Klippet är **gammalt**. https://rows.com/docs/api ger 404, och sidan
    anger att Rows har gått upp i Superhuman. Integrera inte efter gamla
    TikTok-instruktioner.
- **Zeus i dag:** rapportvägen finns redan.
  - Insikter och lärandestatistik (105).
  - Leveransrapport (063).
  - Månadens netto (`zeus_manad_netto`).
  - Vyerna i Kommandobryggan.

  KPI:erna räknas i SQL på faktiska rader, med period och källa.
- **Rekommendation:** ingen ny tjänst. Om något behövs är det en
  kontroll att summorna stämmer i befintliga vyer, inte ett verktyg för
  grafer.

## G. Research och minne: NotebookLM och Unriddle

- **TikTok:**
  - NotebookLM: https://www.tiktok.com/@willfrancis24/video/7418967534050888992
  - Unriddle: https://www.tiktok.com/@adam.digital/video/7305366635362159880
- Produkternas aktuella automation och API är inte kontrollerade.
- **Zeus i dag:**
  - `docs/LESSONS.md`.
  - Lärdomar som data i målet (105, `beslut.py`).
  - Rådets underlag och källor i idékorten.
  - Underlaget från fil (110).
- **Rekommendation:** behåll källhänvisningarna i Zeus nuvarande minne.
  Ingen ny integration utan en verklig lucka.

## H. Media- och produktionsresurser

Nyttan är villkorad (medel). Inga integrationer är verifierade.

| Klipp | Vad det visar |
|---|---|
| https://www.tiktok.com/@setups_ai/video/7675325341992357150 | logoai.com/design/animated-logo (syns i videobilden). |
| https://www.tiktok.com/@setups_ai/video/7689042090214313246 | watabou.github.io/dwellings, fantasykartor. Bara relevant för ett godkänt spel- eller assetprojekt. |
| https://www.tiktok.com/@setups_ai/video/7496880969929002271 | VFX-assets. |
| https://www.tiktok.com/@nathanhodgson.ai/video/7483969678092684566 | Infography. |
| https://www.tiktok.com/@sebastienjefferies/video/7248674980316187931 | InVideo. |
| https://www.tiktok.com/@sebastienjefferies/video/7250114687981882650 | Munch, som nu omdirigeras till https://www.munchstudio.com/. |

- **Rekommendation:**
  - Kontrollera aktuellt API, export, licens och kostnad innan något
    används.
  - Kopiera inga videor från tredje part. Spara länken och vår egen
    analys.

## Sammanställning

Den här tabellen sammanfattar spåren för Tobias.

| Spår | Lucka i Zeus | Affärspotential | Arbete | Teknisk svårighet | Kostnad | Prov | Beslut |
|---|---|---|---|---|---|---|---|
| A. n8n-mönster | Ingen. Felkö, omförsök, godkännande bundet till parametrar, utfall och spårbarhet finns redan (042, 095, 101, 103). | Låg, eftersom det redan finns | – | – | 0 kr | Inget prov behövs | **Ingen åtgärd.** Mönstret bekräftar arbetssättet. |
| B. Återbruk av innehåll (OpusClip) | Ja: ingen klippning av video. Mätningen (UTM 091, Stripe 083) finns. | Hög för projekt med eget videomaterial | Medel | Medel: API, publicering och licens | Abonnemang eller per minut, okänt tills API och pris är kontrollerade | Ett godkänt projekt: 1 demo, klippförslag, Tobias godkänner, UTM i 14 dagar | **Vänta** på ett projekt med videomaterial. Kontrollera API och pris först. |
| C. Designreferens före kod | Delvis: ingen låst designreferens eller acceptanskriterier före ett projektbygge. Granskningen sker efteråt. | Medel: färre omtag i byggen | Litet: fält i byggets godkännande, och granskningen jämför mot dem | Låg | 0 kr (Stitch behövs inte för att låsa en referens) | Nästa projektbygge med en referensbild och 3–5 kriterier | **Föreslås.** Tobias beslut om ett litet bygge. |
| D. Driftguider (Tango) | Litet: guiderna saknar skärmbilder för ägarens steg. | Låg till medel: lägre tröskel för Tobias | Litet | Låg | 0 kr med befintliga verktyg | En guide (spara nyckel och sätt tak) med skärmbilder | **Kan göras som dokumentation** utan nytt verktyg. |
| E. Mobilappar | Ingen förrän ett projekt kräver det | Villkorad | Stort | Hög | Konton, butiker och underhåll | – | **Ingen åtgärd.** |
| F. Rapportering (Julius, Rows) | Ingen. SQL-rapporter och vyer finns; Rows är föråldrat. | Låg | – | – | – | – | **Ingen åtgärd.** |
| G. Research och minne | Ingen verklig lucka | Låg | – | – | – | – | **Ingen åtgärd.** |
| H. Mediaresurser | Ingen förrän ett projekt behöver dem | Villkorad | Varierar | Varierar | Licens och kostnad okända | – | **Ingen åtgärd.** Kontrollera licens först. |

**Slutsats:** de bästa nya spåren är återbruk av eget innehåll (B) och en
designreferens före kod (C). De bekräftade mönstren (A, D) finns i stort
sett redan. Inget av spåren motiverar en ny plattform.

Fullständigt länkregister med 179 poster och status per post:
[bilaga till paket 2](2026-10-18-tiktok-paket-2-register.md).
