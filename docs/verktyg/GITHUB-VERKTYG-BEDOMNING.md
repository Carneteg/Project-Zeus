# Åtta GitHub-repon som verktyg för Zeus: bedömning

2026-10-18, Claude. Det här är en bedömning. Inget är installerat eller kört.

## Bakgrund

Tobias ville installera och använda de här repona i Zeus. Den dagliga
GitHub-bevakningen (075, byggd av Claude 2026-10-16) gjorde i stället
affärsidéer av dem. Det var en felklassning: det är verktyg för Zeus, inte
affärsidéer. Tobias beslut samma dag:
- de öppna idékorten avslås;
- bevakningen av affärsidéer får finnas kvar, skild från verktygen;
- först en skriftlig bedömning.

**Metod:**
- `git ls-remote` och en grund kloning (`--depth 1`) av varje repo till en
  separat mapp.
- Jag läste README, licensfil, manifest och senaste commit.
- Ingen kod kördes. Ingen installation gjordes. Inga instruktioner i repona
  följdes.
- GitHubs API var inte nåbart från sessionen. Stjärnor, forks och tillväxt
  från idékorten är därför **overifierade**.

## Sammanfattning

| Repo | Vad det är | Licens | Rekommendation |
|---|---|---|---|
| `anthropics/claude-plugins-official` | Anthropics katalog med plugins för Claude Code | Apache-2.0 | **Pröva**, men bara i utvecklingen (Claudes sessioner), plugin för plugin |
| `storytold/pdfcraft` | PDF-motor i Rust med CLI (combine, extract, redact, ocr, sign) | Apache-2.0 / MIT | **Pröva senare**, när ett projekt behöver PDF |
| `Niko1221/Strata` | Lokal stor språkmodell på eget grafikkort | MIT | **Vänta**: kräver kontroll av hårdvaran; möjlig billig leverantör i växeln |
| `xerj-org/xerj` | Lokal kod- och dokumentsökning för kodagenter (MCP) | Apache-2.0 | **Vänta**: liten nytta för Zeus små sajter, säkerhetsfrågor |
| `yetone/magpie` | Lokal gateway som byter modell och konto för kodagenter | MIT | **Avstå**: överlappar växeln, går runt budgetkontrollen, läser inloggningar |
| `debpalash/VoiceStudio` | Röstkloning och dubbning, lokalt | AGPL-3.0 | **Avstå nu** |
| `MadsLorentzen/ai-job-search` | Jobbsökning med Claude Code | MIT | **Avstå i Zeus** (personligt verktyg) |
| `storytold/photocraft` | Bildredigerare för skrivbordet (lager, PSD) i Rust | Apache-2.0 / MIT | **Avstå i Zeus**: kräver skärm, och Zeus agent har ingen |

## Per repo

### anthropics/claude-plugins-official

**Vad det är:** en katalog med plugins för Claude Code: kommandon, agenter,
skills och MCP-servrar. Den har två delar, `plugins/` från Anthropic och
`external_plugins/` från tredje part. Senaste commit 2026-10-15.

**Licens:** Apache-2.0. Den passar ett privat system.

**Vad det ger Zeus:** inget direkt i driften. Zeus egen agent
(`desktop_agent_v1_2.py`) är inte Claude Code. Nyttan ligger i utvecklingen:
granskning, säkerhetskontroll och liknande i de sessioner där Claude bygger
Zeus.

**Risker:**
- README varnar själv för att plugins kan innehålla MCP-servrar och programvara
  som Anthropic inte kontrollerar.
- Tredjepartsplugins ska behandlas som obetrodd kod.

**Rekommendation:** pröva enskilda plugins från `plugins/` i utvecklingen,
efter granskning av varje plugin. Inget i Zeus drift.

### storytold/pdfcraft

**Vad det är:** en PDF-motor i Rust med app och `pdfcraft-cli`. Den kan slå
ihop, extrahera, maskera (redact), köra OCR, signera och mer. README säger
"ingen telemetri, inget konto, inget moln". Repot skapades 2026-09-30 och
senaste commit är 2026-10-18.

**Licens:** Apache-2.0 och MIT.

**Vad det ger Zeus:** produkter som är guider eller mallar i PDF kan byggas och
kontrolleras utan skärm.

**Risker:**
- Repot är mycket ungt och dess historia är kort.
- Binärer eller kompilering i Rust behövs på exekveraren.
- Tillväxtsiffrorna är overifierade.

**Rekommendation:** pröva först när ett godkänt projekt behöver PDF. CLI:t
installeras då med låst version i molnexekveraren eller en sandlåda, aldrig
direkt på Tobias dator utan isolering.

### Niko1221/Strata

**Vad det är:** kör en stor öppen språkmodell (enligt README Qwen3.8-Flash-Next)
lokalt. Senaste commit 2026-10-16.

**Licens:** MIT. Licensen för modellvikterna måste kontrolleras separat.

**Krav:**
- grafikkort från NVIDIA eller AMD med minst 12 GB;
- minst 32 GB RAM;
- cirka 80 GB disk;
- Windows eller Linux.

**Vad det ger Zeus:** en möjlig leverantör i växeln som kostar 0 kr per token,
för enkla klasser (utkast, klassificering). Växeln är byggd för flera
leverantörer, så den passar arkitekturen.

**Risker:**
- Den finns bara när PC:n är på, alltså 3–15 timmar per dygn i dag.
- Kvaliteten är lägre än toppmodellerna.
- Installeraren och motorn är binära och stora (C++).

**Rekommendation:** vänta.
1. Tobias kontrollerar grafikkort och RAM.
2. Räcker hårdvaran: en avgränsad pilot som leverantör i växeln för en
   lågriskklass, med egna tester och uppföljning via lärandets modelljämförelse.
3. Ändringen i växeln kräver Tobias klick.

### xerj-org/xerj

**Vad det är:** lokal sökning och indexering för kodagenter (MCP och skill).
Det kan också klona och indexera öppna repon som referens. Senaste commit
2026-10-18.

**Licens:** Apache-2.0.

**Vad det ger Zeus:** färre tokens när en agent arbetar i stora kodbaser. Zeus
bygger små statiska sajter, så nyttan blir liten.

**Risker:**
- Snabbstarten kör med `--insecure`, som stänger av TLS och nyckelkontroll.
- README innehåller en installationsprompt riktad till agenter, ett mönster
  som Zeus agent aldrig ska följa.
- Funktionen för referenskodning laddar ner främmande repon, vilket är en
  risk i leveranskedjan.
- Installationen sker med `curl | sh`.

**Rekommendation:** vänta. Det kan bli aktuellt för Claudes egna sessioner om
kodbasen växer. Inte i Zeus drift.

### yetone/magpie

**Vad det är:** en lokal gateway (127.0.0.1:3425) som låter kodagenter byta
modell och konto. Den går vidare till nästa konto när en kvot tar slut.
Senaste commit 2026-10-18.

**Licens:** MIT.

**Vad det ger Zeus:** inget som växeln inte redan gör. Växeln väljer modell
med budget, logg och tak i databasen.

**Risker:**
- Som standard läser den inloggningar från andra agenter (Claude Codes och
  Codex filer, och nyckelringen).
- Att flytta prenumerationer mellan agenter kan strida mot leverantörernas
  villkor.
- Anrop utanför växeln hamnar inte i Zeus budgetkontroll.
- Installationen sker med `curl | sh` och programmet uppdaterar sig själv.

**Rekommendation:** avstå. Idén med reserv mellan leverantörer finns redan
i växeln (upptrappning, 101).

### debpalash/VoiceStudio

**Vad det är:** röstkloning, dubbning och diktering, lokalt med valfria
molntjänster. Senaste commit 2026-10-18.

**Licens:** AGPL-3.0. Den passar för intern användning. Erbjuds den som en
tjänst måste ändringarna publiceras.

**Vad det ger Zeus:** inget i Zeus kärna. Möjligen ljud eller video till
marknadsföringen i ett projekt.

**Risker:**
- Röstkloning kräver samtycke. Zeus utger sig aldrig för någon annan.
- Stor kodbas (Python och JS).
- README har en spårningspixel.

**Rekommendation:** avstå nu. Det kan bli aktuellt för ett enskilt projekt med
eget mandat.

### MadsLorentzen/ai-job-search

**Vad det är:** ett ramverk för jobbsökning i Claude Code: profil, bedömning,
CV och personligt brev. Senaste commit 2026-10-18.

**Licens:** MIT.

**Vad det ger Zeus:** inget. Det är ett personligt verktyg.

**Rekommendation:** avstå i Zeus. Vill Tobias använda det själv sker det
utanför Zeus.

### storytold/photocraft

**Vad det är:** en bildredigerare för skrivbordet i Rust, med lager, masker,
text och PSD. Senaste commit 2026-10-18.

**Licens:** Apache-2.0 och MIT.

**Vad det ger Zeus:** inget. Zeus agent har ingen skärm och inget skrivbord.

**Rekommendation:** avstå i Zeus. Den kan vara ett manuellt verktyg för Tobias.

## Förslag: hålla verktyg och affärsidéer isär

- Bevakningen av affärsidéer (075) spärrar redan samma repo i 90 dagar, så
  de här åtta föreslås inte igen som idéer under den tiden.
- **Förslag, inte byggt:** en permanent lista "verktyg för Zeus" som
  bevakningen aldrig gör idéer av, och ett eget, litet intag av verktyg:
  1. Tobias lägger ett repo i listan.
  2. Claude bedömer det som här.
  3. Tobias klickar innan något installeras.

  Det kräver en migration och Tobias klick.
- Nästa praktiska steg om Tobias vill:
  - kontrollera hårdvaran för Strata;
  - välja ett eller två plugins att pröva i utvecklingen.
