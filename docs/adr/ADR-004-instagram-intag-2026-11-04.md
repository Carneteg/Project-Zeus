# ADR-004: Intag från sparade Instagram-inlägg (2026-11-04)

- **Status:** Beslutad plan. Inget är byggt eller importerat. Varje parkerad punkt kommer tillbaka som en egen fråga
  när dess steg är aktivt. Planen godkändes av Tobias 2026-11-04.
- **Datum:** 2026-11-04
- **Utfört av:** Claude
- **Underlag:**
  - Tobias intagsdokument "Zeus – intag från sparade Instagram-inlägg" (51 inlägg, via Claude Cowork).
  - `docs/zeus/UPPDRAG.md` §9, som säger: inga nya projekt, agenter eller leverantörer medan aktivt steg har rött bevis.
  - Licensregeln för `third_party/`.
  - `docs/verktyg/GITHUB-VERKTYG-BEDOMNING.md`, enligt vilken verktyg inte är affärsidéer.
  - Inga betalda modellanrop gjordes.

## Frågan

Vilka av fynden ska Zeus ta in, i vilket steg, och vad får göras nu?

## Verifierat 2026-11-04

**Metod:** `git ls-remote` gav HEAD-sha. En grund hämtning gav LICENSE-filen.

**Stjärnantalen i intagsdokumentet är inte kontrollerade.** GitHub-API:t nås inte från molnsessionen.

| Repo | HEAD-sha | Licens |
|---|---|---|
| cloudflare/agents | `455b47ec93f99f306f644ac06bc8b72b0627c1fc` | MIT (Cloudflare) |
| cheaper-inference/OmniRoute | `96eb88c1ee48c6d9fc42d9a11038d539f4f93c78` | MIT, men upphovsrätten står på en privatperson (diegosouzapw) och inte på organisationen. Ursprunget ska kontrolleras före import. |
| github/spec-kit | `a227e38315cd38172b04f2fb8f06ce8b69b38331` | MIT |
| addyosmani/agent-skills | `301b02b12bff98e4688e6984af6556802322bbde` | MIT |
| usestrix/strix | `6b7ae2ebe4d47037a927aade23265ff4e4f27e84` | Apache-2.0 |
| ethanplusai/harvey | `6b6a23a789090e165802baef4104ee4618a3e169` | MIT |
| mattpocock/skills | `4ae2317ddb22b046e26455e4f9c9b3aaaf62212d` | MIT |
| cloudflare/agentic-inbox | `48039bb6785af34e592c2966f87cde2b255c4c80` | Apache-2.0 |
| heygen-com/hyperframes | `7e717189c5f89e1bf36a267ecd734eaa608f012c` | Apache-2.0 |
| danny-avila/LibreChat | `f4154b649efa37e1345ccc517a4d8d1ed2178c82` | MIT |

Två fynd har ingen verifierad licens:
- **EmbeddingGemma 2** är en modell, inte ett repo. Modellvillkoren ska kontrolleras separat innan den blir kandidat i Växeln.
- **Founder-skills** ("första 100 kunderna") har inget identifierat repo.

Shan är HEAD på kontrolldagen. En import pinnar den sha som granskas vid importen och får ett eget importkvitto.

## Nivå A: tas in, i rätt steg

| # | Fynd | Värde | Kostnad | Risk | Steg |
|---|---|---|---|---|---|
| A7 | **CLI före MCP** (princip) | Billigare och deterministiskt. Ett litet CLI ger kod först och AI sist. | 0 kr | Låg | **Nu.** Principen nedan gäller från i dag. |
| A4 | **Granskningspanel med motpartsroller** (mönster) | Stärker regeln att samma provider inte både bygger och slutgodkänner. | Modelltokens per granskning. Räknas in i 500 kr-taket. | Låg | **Nu, som krav i merge-pilotens specifikation.** Ingen kod förrän piloten byggs. |
| A3 | **Spec-drivet bygge** (spec-kit, agent-skills) | Ordningen krav → plan → uppgifter → verifiering före kod. Planen ligger i filer, så en ny session kan fortsätta. | 0 kr för mallen | Låg för mallen. Medel för en import av ett ramverk. | **Steg 2, byggordrar.** Bara mallen nu. Ingen import förrän byggordrarna är aktivt steg. |
| A1 | **Code Mode / programmatic tool calling** | Kan sänka tokenkostnaden kraftigt vid verktygsanrop. Påverkar "kostnad per accepterat utfall" direkt. | Bygge i routerfunktionen, sedan mätning | Medel. Sandlådan kör modellskriven kod. | **Steg 5, kalibrering.** Mäts före och efter mot försöksloggen. |
| A2 | **OmniRoute** | Färdig logik för providerkatalog, fallbackkedjor och kvotbyte. | Granskning och anpassning till Växeln | Medel. Oklart ursprung, och stor kodbas. | **Steg 5, kalibrering.** Bara som referens eller utvald kod i `third_party/`, aldrig som extern tjänst. |
| A6 | **Strix** | Automatiskt säkerhetstest före publicering, med PoC och förslag på rättning. | Modelltokens per körning | Medel. Den kör angrepp. | **Steg 6, import och skanning.** Den får bara köras mot egna appar och staging, i publiceringsgrinden. |
| A5 | **Juridisk checklista** i publiceringsgrinden | Billig riskreducering för GDPR (självhostade typsnitt, cookiesamtycke, integritetspolicy) och åldersgrind. | 0 kr. Den är deterministisk. | Låg | **När första projektcell ska publicera.** |
| A8 | **Efterfrågebevis via kundklagomål** | Ger ett bevisbetyg på verkliga klagomål innan ett bygge godkänns. | Modelltokens och extern datainsamling | Medel. Skrapning och plattformsvillkor. | **Idétratten, senare.** Extern insamling kräver ett eget ja. |

### Principen i A7: CLI före MCP

När ett verktyg saknar en bra och smal MCP bygger vi ett litet CLI som agenten anropar. Det har tre egenskaper:
- deterministisk utdata (JSON);
- inga hemligheter i argumenten;
- en tydlig felkod.

Två situationer ger MCP före CLI:
- när en officiell MCP redan finns och har smalare behörighet;
- när verktyget behöver ägarens inloggning.

### Kravet från A4 på merge-piloten

Granskarna körs på en annan provider eller modell än byggaren. Panelen har sex roller:
1. kravkontroll;
2. tydlighet;
3. skeptiker;
4. specialist;
5. redaktör;
6. slutgranskare som rangordnar rättningarna.

Panelen ger underlag. Beslutet att merga ligger kvar hos Tobias.

## Nivå B: parkeras med steg-tagg

Nivå B läggs **inte** i idétratten (`zeus_ide_skapa`), av två skäl:
- En ny idé startar Rådets bedömning, och den kostar pengar.
- Beslutet 2026-10-18 säger att verktyg inte ska göras till affärsidéer.

Fynden står i stället här och som roadmapposter i kolumnen "planerat". Om Tobias ändå vill ha något av dem i idétratten krävs ett eget ja med kostnad per idé.

| Fynd | Licens | Steg och villkor |
|---|---|---|
| Harvey (säljagent) | MIT | **Steg 4, kommersiell drift.** Kräver egen avsändardomän med SPF, DKIM och DMARC, plus uppvärmning. Varje externt mejl går via Tobias. |
| cloudflare/agentic-inbox | Apache-2.0 | **Steg 4.** Svar på projektcellernas kundmejl väntar på godkännande. |
| mattpocock/skills | MIT | **Parkerad.** Granskas skill för skill när ett behov finns, aldrig som helhet. |
| heygen-com/hyperframes | Apache-2.0 | **Parkerad.** Bara om ett projekt behöver video. |
| LibreChat | MIT | **Parkerad.** Bara som referens för UX, eftersom Kommandobryggan redan finns. |
| EmbeddingGemma 2 | Ej verifierad | **Parkerad som kandidat i Växeln.** Bara om minnessök behövs. Villkoren kontrolleras först. |
| Founder-skills "första 100 kunderna" | Okänd | **Oidentifierad.** Repot måste hittas och licensen kontrolleras först. |

## Nivå C: tas inte in

Dessa är avvisade, så att ingen tar in dem igen:

| Fynd | Skäl |
|---|---|
| MiroFish | AGPL-3.0 är spärrad. Idén kan på sin höjd inspirera A8. |
| AWS Infinity | Onödigt vid 3–10 projekt. |
| n8n-flöden | Zeus kör inte n8n. |
| Agent Reach | Zeus gör ingen omvärldsbevakning. |
| Firebase- och Cloud Run-skills | Zeus kör på Supabase. |
| Övriga konsumentlistor och memes | Saknar värde för Zeus. |

## Slutsats

Bara A7 (princip) och A4 (krav i specifikationen) gäller nu. Resten parkeras med steg-tagg.

**Det här görs inte nu:**
- ingen import till `third_party/`;
- ingen Edge Function;
- inga externa anrop;
- inga betalda körningar.

**Det här kräver Tobias godkännande i Kommandobryggan:** allt som kostar pengar, publicerar, skickar externa meddelanden eller höjer mandatet.

## Uppföljning

- **Roadmapposter**
  - Skrivs med `zeus_roadmap_satt` i kolumnen `planerat`.
  - Nycklar `ig.*`, en per punkt i A och B. Detaljfältet anger steg, licens och sha, med ref `ADR-004`.
  - Skrivs efter merge och efter Tobias ja till SQL-skrivningen.
- **Import**
  - När en punkts steg blir aktivt kommer en egen fråga.
  - Den innehåller uppskattning, kostnad och risk, plus importkvitto med pinnad sha.
