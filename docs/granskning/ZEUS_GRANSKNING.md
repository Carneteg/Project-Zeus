# ZEUS_GRANSKNING

Oberoende granskning av Project Zeus. Avläst 2026-11-11 mellan 06:40 och 07:10 UTC enligt databasens klocka. Granskningen var enbart läsning: ingenting ändrades, installerades eller kommenterades under den. Rapporten lades in i repot efteråt, på ägarens uttryckliga order samma dag.

## 0. Åtkomst och avgränsning

**Märkning.** FAKTA = jag har sett det i källan som anges. ANTAGANDE = rimlig slutsats som inte är direkt belagd. GISSNING = min bedömning. Tider är UTC; svensk tid är en timme senare.

**Det här kom jag åt**

- Repot Carneteg/Project-Zeus, huvudversionen `b221c01` (11 nov 00:24). Kopian har bara historik från 7 november.
- GitHub för samma repo: körningar, PR:er och ärende #143.
- Supabase-projektet Project Zeus: tabeller, funktioner, schemalagda jobb, migreringshistorik, loggar för de senaste 24 timmarna, koden i de driftsatta funktionerna och namnen i Vault (aldrig värden).
- Kommandobryggans publika adress, alltså sidans fil men inte det inloggade läget.
- Den bindande planen, se nedan.

**Det här kom jag inte åt**

- **Vercel.** Anslutningen ser teamet men noll projekt. Driftsättningar, körloggar och miljövariablernas namn kunde inte läsas. Felet är känt i repot sedan 11 oktober (`docs/LESSONS.md:103` och `:862`). Jag hämtade i stället den serverade sidan och jämförde med repot: de är identiska.
- **cc-dashboard.** Finns inte bland de repon jag når och ordet förekommer inte i Zeus-repot. Inte granskat. Säg var det ligger.
- **Kravspecen.** "Zeus kravspec – lärdomar från Hercules" nämns som källa i tre kodfiler, och planen hänvisar till `Zeus_teknisk_specifikation_2026-10-26.docx` i ChatGPT-projektet "Projekt Zeus". Ingen av dem finns i repot. Inte lästa.
- Leverantörernas egna konton. Krediter är bedömda ur Zeus logg över verkliga anrop.
- Projektrepot för Polymorphic och repot zeus-produkter. Inte lästa.
- Kontots övriga Supabase-projekt. Inte lästa, enligt repots regel.

**Den bindande planen finns inte i huvudversionen.** "Zeus — AI innovation review and dependency-ordered execution plan" (ägarbeslut 26 oktober) ligger utanför repot: som en färdighet i ditt Claude-konto, enligt sin egen rubrik som en Word-fil i ChatGPT-projektet "Projekt Zeus", och i PR #248, som stängdes 27 oktober utan att införas. Jag har läst den från PR #248 (filen `docs/plan/GENOMFORANDEPLAN-2026-10-26.md`, 356 rader). `docs/zeus/UPPDRAG.md:5–6` säger att planens stegordning och grindar gäller vid krock. FAKTA.

**Inga provanrop gjordes.** Ett betalt provanrop hade varit en skrivning och en kostnad. Leverantörerna är bedömda ur de 3 805 anrop som redan finns loggade.

**Min roll.** `docs/zeus/ROLLER.md:23` säger att granskarrollen är obemannad. Uppdraget gavs av ägaren direkt i chatten och fanns inte i repot när granskningen gjordes. Av `docs/LESSONS.md` är rad 1–380 och 776–885 lästa i sin helhet, resten genom riktad sökning. Två delgranskningar gjordes av underagenter: driftsatt kod mot repot, och styrdokumentens motsägelser. Det jag använder därifrån har jag själv stickprovskontrollerat.

---

## 1. Slutsats

Zeus fungerar som spärr- och bokföringssystem, inte som leveranssystem. Mot den bindande planens grindar och uppdragets mål:

1. **Etapp 0, känt och sammanhängande läge i drift: NEJ.** Växeln och databasen kör olika versioner av samma ändring, och nattens tester är röda.
2. **Etapp 1, prov per uppgiftstyp och fungerande OpenAI-väg: NEJ.** Proven finns inte. OpenAI har 0 lyckade anrop av 24.
3. **Etapp 2, säker övertagning av ett befintligt projekt: NEJ.** Mingle importerades i dag. Ingen baslinje finns.
4. **Etapp 3, en förbättring hela vägen till drift och återställning: NEJ.** Senaste godkända bygget var 5 november. Inget är publicerat.
5. **Etapp 4–6, betalning, mätbar självförbättring och 75 000 kr i månaden: NEJ.** 0 kr verifierad intäkt.
6. **Billigaste leverantör som klarat provet: NEJ.** 74 % av novembers uppdrag och 87 % av all modellkostnad gick till Anthropic.
7. **Högst fem ägartimmar i veckan, beslut bara i Kommandobryggan, du ska inte behöva merga: NEJ.** Tiden mäts inte, och du godkänner varje merge och migrering i chatt.
8. **Databasen äger budget och spärrar: JA.** 952 kr i modellkostnad i november mot taket 5 000 kr.
9. **Overifierat arbete markeras aldrig som lyckat: DELVIS.** Byggorderna bedöms ärligt, men 22 av 262 "klara" uppdrag bär ett underkännande eller ett stopp.

---

## 2. Mål och syfte, och glappet mot nuläget

### 2.1 Vad Zeus ska vara

- Ditt leveranssystem och styrande organ: bygga och driva beställda lösningar så automatiskt som möjligt, driva portföljen mot 75 000 kr i månaden i passiv nettointäkt, till lägsta kostnad per godkänt resultat, utan att överspendera eller fastna i loopar. FAKTA (`docs/zeus/UPPDRAG.md:17–22`).
- Växeln ska välja bland Claude, OpenAI, Gemini, Mistral och Kimi efter lägst kostnad per godkänt resultat. FAKTA (`UPPDRAG.md:123`).
- Zeus beslutar själv. Ditt ja behövs bara första gången något rör andra människor. Om merge: "jag skall inte behöva göra detta". FAKTA (`docs/zeus/AUTONOMI.md:13–22`, beslut 5 november).
- Kommandobryggan är den enda ytan. FAKTA (`UPPDRAG.md:97–105`).
- Minst 75 000 kr i månaden tre månader i rad, och du lägger högst fem timmar i veckan. FAKTA (`docs/PLAN.md:27–32`).
- "Zeus är klar" i första omgången när ett riktigt projekt har gått från idé till verifierad försäljning, synligt i Kommandobryggan med kvitto. FAKTA (`docs/plan/KOORDINERING-2026-11-04.md:40–44`).

**Den bindande planen** säger att det närmaste målet inte är åtta projekt och inte allmänt självbygge, utan ett enda importerat projekt genom en hel, återhämtningsbar och ekonomiskt sann loop. Den har sju etapper, och nästa får börja först när grinden är passerad. FAKTA (PR #248, filen rad 15 och 271–321).

| Etapp | Klart när (förkortat) |
|---|---|
| 0. Sanning och frysning | En person kan säga exakt vad som är i drift. Testerna på aktuell version är gröna. Inga leverantörer som inte behövs läggs till förrän etapp 3 är klar (rad 275) |
| 1. Bevisbänk | Frysta prov per uppgiftstyp finns. OpenAI-vägen är lagad och verifierad. Kostnad per godkänt resultat syns per väg |
| 2. Säker övertagning | Ett befintligt projekt är inventerat, satt i karantän och har en baslinje |
| 3. Vertikal skiva | En liten förbättring har gått hela vägen till drift, och återställning är provad |
| 4. Begränsad drift | Betalning till leverans fungerar och stäms av |
| 5. Självförbättring | Minst en egen förbättring ger mätbart bättre resultat. Annars ska den vara avstängd |
| 6. Portfölj | 75 000 kr i tre månader, högst fem ägartimmar i veckan |

Planens egen sammanfattning: måttet på framsteg ska vara verifierade affärsloopar, inte fler agenter och funktioner (rad 350).

### 2.2 Glappet

| Mål | Nuläge | Källa (FAKTA) |
|---|---|---|
| Etapp 0: känt läge, gröna tester | Växeln i drift är inte huvudversionen. `README.md` har fel om fem migreringar. Nattens tester har varit röda sedan 8 nov | delgranskning av driftsatt kod; `README.md:119–125`; `zeus_selftest_logg` |
| Etapp 1: prov per uppgiftstyp | 0 rader. Proven utgick 15 oktober | `zeus_modell_godkannande`; `docs/PLAN.md:69` |
| Etapp 0: inga nya leverantörer | DeepSeek, MiMo, DeepInfra och Nebius lades till eller aktiverades 6 november | `zeus_providers`, `zeus_routing` |
| Etapp 5 efter etapp 3 | Zeus självbygge startade 3 november | `zeus_byggplaner` |
| Första verifierade kronan | 0 kr, 0 intäktsrader | vyn `zeus_plan_grindar`; `board_revenue` |
| 14 stabila dygn i rad | 0 av de 17 senaste dygnen var stabila | vyn `zeus_drift_dygn` |
| Projekt i drift | "Inget projekt är live och ingen intäkt är verifierad" | `README.md:99`; `zeus_projektbyggen` |
| Flera leverantörer | Av 199 uppdrag i november fick Anthropic 147, Gemini 26, Mistral 14, Kimi 6, OpenAI 0 | `zeus_vaxel_log` |
| Automatisk drift | 1 av 175 sammanslagningar gjordes av Zeus egen verkställare. 7 av 259 PR:er öppnades av Zeus egen byggare | `zeus_merge_rapport`, `zeus_agent_pr` |
| Arbete på produkter | 76 sammanslagningar till Zeus eget repo sedan den senaste byggordern. Ingen rör en produkt | git-historiken, PR #616–#724 |

### 2.3 Vad som faktiskt finns

**Bevisat i drift (FAKTA)**

- Databasen med budgettak och spärrar som faktiskt nekar.
- Molnarbetaren: 297 körningar i GitHub. Kedjan uppdrag → modell → svar → logg fungerar mot Anthropic.
- Växeln version 24, med tekniskt lyckade anrop mot Anthropic, Gemini via Vertex, Mistral och Kimi via Moonshot.
- Kommandobryggan. Sidan som serveras är byte för byte samma som i repot (1 309 727 byte).
- 8 godkända byggorder för 225 kr: fem i Polymorphics prototyp och tre små i Zeus eget repo.

**Installerat men aldrig bevisat (FAKTA)**

- Det nya "objektiva modellvalet" (migrering 279–281, installerat 10 nov 16:24–17:38). Molnet var redan avstängt, så det har aldrig körts skarpt. `README.md:34` säger själv att slutbeviset på två leverantörer återstår.
- Återprov av leverantörsanslutningar. Jobbet har gått 2 525 gånger, och tabellerna har 0 rader.
- Koden för OpenAI, Gemini AI Studio, DeepSeek och Xiaomi MiMo. Inget lyckat anrop finns.
- 83 av 207 tabeller är tomma enligt databasens statistik, bland dem utskick, betalning, intäkter och kanvas.

**Finns bara på papper (FAKTA)**

- Kimi via DeepInfra och Nebius är markerade aktiva, men Växeln saknar kod för dem.
- "Codex", "Claude Code" och "Jules" står först i routingen för stor kodning, men ingen kod kör dem.
- Växelns nya urvalskod är mergad men inte driftsatt.
- Tio parkerade PR:er, bland dem automatisk merge och automatisk drift (`docs/zeus/IDEKO.md`).
- Migrering 222, 269, 270 och 282 är inte installerade. Funktionerna jev-prova och marknadsdata finns i repot men inte i drift.

**Omfånget (FAKTA):** 207 tabeller, 1 223 databasfunktioner, 303 automatiska regler (triggers), 22 schemalagda jobb, 258 installerade databasändringar, 26 arbetsflöden i GitHub och 405 dokument, varav 151 granskningsdokument. Portföljen är tre projekt och 0 kr.

### 2.4 Projekten

| Projekt | Status i databasen | Senaste verkliga framsteg | Står still på | Väntar på |
|---|---|---|---|---|
| Polymorphic AI Engine | Aktiv, fas Validering sedan 7 nov | 3 nov 13:04: del 5 godkänd och mergad | Dödläge, se B05. Dessutom ett test i projektrepot som är rött för alla byggare | Trasig komponent. Formellt "ägarens Proceed" på en rapport som inte finns |
| Zeus (självbygget) | Aktiv, fas Pausat sedan 3 nov | 5 nov 15:35: PR #533 godkänd | Plan version 5 har fyra delar kvar. Del 2 och 3 avfärdades 7 nov. Ingen ny order sedan dess | Ingenting alls. Ingen äger nästa steg |
| Mingle | Aktiv, importerat 11 nov 06:25 | Inget ännu | Första uppdraget (systemkarta) ligger i kö | Molnet, som är avstängt |
| Lärande 146 (prov) | Dödat 29 okt | – | – | – |
| Refraim, Aurefold | Finns bara som arbetsytor med budget 0 kr och Växeln av | Inga uppdrag någonsin | Inte importerade | Ditt beslut. Importen av Aurefold står som väntande sedan 7 nov (`docs/zeus/LAGE.md:503`) |
| Elpris och dina övriga projekt | Finns inte i Zeus databas | – | – | – |

Därtill 11 idéer: 9 avslagna och 2 godkända (Polymorphic och Mingle). FAKTA (`board_projects`, `zeus_byggorder`, `zeus_byggplaner`, `zeus_ideer`, `zeus_workspaces`).

### 2.5 Motsägelser i styrdokumenten

| Fråga | Det ena | Det andra | Vad som gäller senast |
|---|---|---|---|
| Vilket dokument styr? | Planen (`UPPDRAG.md:5–6`), AUTONOMI (`AUTONOMI.md:7`), ROLLER (`ROLLER.md:3`) | ROADMAP (`docs/ROADMAP.md:5`), BOARD_OS (`ROADMAP.md:31–32`), ZEUS-UPPDRAG "v1.2" (`CLAUDE.md:93`, filen är version 2.1), SAMARBETE (`AGENTS.md:61`) | Efter datum: ROLLER 10 nov, #681 9 nov, AUTONOMI 5 nov. Sju dokument gör anspråk på att gälla först |
| Finns en granskare? | "Claude är oberoende granskare" (`LAGE.md:257–258`, 7 nov) | "Granskare: ingen aktiv" (`ROLLER.md:23`, 10 nov) | Ingen granskare är bemannad |
| Krävs oberoende granskning? | Ja (planen; `AUTONOMI.md:54`, `LAGE.md:592`, `UPPDRAG.md:142`) | Nej, frivillig (`KVALITET.md:3`, beslut #681, 9 nov) | Frivillig. Men databasen kräver fortfarande en annan leverantör för granskningsanrop |
| Vem mergar och driftsätter? | Alltid du (planen, 26 okt). Sedan Zeus själv (`AUTONOMI.md:22`, `:42`, `:52`, 5 nov) | Ditt ja per merge, per migrering och per provgren (`LAGE.md:5`, `KVALITET.md:12`, `IDEKO.md`, 9–10 nov) | I praktiken du, varje gång |
| Var ges ditt ja till drift? | "Bara Tobias ändrar" registret (`docs/zeus/DRIFT.md:13`) | Alla 27 poster i `DRIFT_JA.json` anger chatten som källa. Sex installerade migreringar från samma period saknar post (241, 244, 245, 246, 255, 266). För 266 skulle posten föras in i efterhand (`LAGE.md:278`) | Chatten |
| Vem har vilken roll? | README pekar ut koordineringsplanen som "aktuella roller" (`README.md:126`). Där samordnar Kimi (`KOORDINERING-2026-11-04.md:3–12`) | Codex samordnar och bygger (`ROLLER.md:21–22`) | ROLLER. Rollerna har bytts minst fyra gånger på tolv dagar: 30 okt, 4, 7 och 10 nov |
| Vad får molnagenten veta? | "Claude äger databasen … ChatGPT äger Sites-gränssnittet" (`docs/cloud/KONTEXT.md:12`) | Codex äger allt (`ROLLER.md`) | Zeus egen agent läser inaktuella roller |
| Får kunddata gå till en modell? | Aldrig (`CLAUDE.md:80`) | Ja, till alla leverantörer (`AGENTS.md:42–44`, 6 nov) | Ja. Claude och Codex läser olika regler |
| Vilket tak gäller? | 500 kr (planen; `PLAN.md:22`), 2 500 kr (`UPPDRAG.md:57`) | 5 000 kr (`README.md:65`, inställningen, 8 nov) | 5 000 kr. Samtidigt har arbetsytorna 1 500 + 4 500 kr, och `LESSONS.md:872` säger att Växelns 2 000 kr är en egen gräns |
| Har Zeus egen cell ett tak? | Inget tak, "genomförs i migration 235" (`UPPDRAG.md:57–58`, `README.md:65`, `CLAUDE.md`) | Migrering 235 finns inte. Den ligger i en parkerad PR (`IDEKO.md`, punkt 1) | Taket gäller. Dokumenten beskriver något som aldrig infördes |
| Vad är i drift? | 240, 261, 262, 263 och 265 är "ej i drift" (`README.md:119–125`) | Alla fem är i drift (`supabase/migrations/STATUS.json`) | STATUS.json |
| Var styr du? | Bara i Kommandobryggan (`UPPDRAG.md:97–105`) | Ärende #143 har 487 kommentarer på tre veckor, och beslut citeras ur chatt | Chatten, i praktiken |
| Vilka modeller? | GPT-6.1 Sol och Codex i nivå 2 (`UPPDRAG.md:136`) | Växeln kan inte använda GPT-6.1 Sol med verktyg, och Codex kan inte anropas | Dokumentet beskriver en förmåga som inte finns |
| Vad ska läsas före ett uppdrag? | `docs/HANDOFF.md` (`.claude/skills/improvement-loop/SKILL.md:14`) | Filen finns inte | Går inte att följa |

---

## 3. Grundorsaker

**Symptomen du ser:** inga uppdrag går till andra leverantörer, projekten står still och dina ja leder ingenstans. Bakom dem ligger fem orsaker.

### G1. Planens etapp 1 hoppades över: inget prov visar att en leverantör klarar en uppgiftstyp

Det här är grunden till att andra leverantörer aldrig släpps in.

- Planen kräver frysta prov per uppgiftstyp och att OpenAI-vägen lagas och verifieras i etapp 1, före övertagning och bygge. Den säger också att loggade anrop inte bevisar att en väg fungerar. FAKTA (PR #248, filen rad 50 och 277–281).
- Den äldre planen krävde samma sak: tio provuppgifter per klass med facit. FAKTA (`docs/PLAN.md:162`).
- Provuppgifterna utgick 15 oktober och byggdes aldrig om. FAKTA (`docs/PLAN.md:69`).
- Tabellen som ska bära resultaten har 0 rader. FAKTA (`zeus_modell_godkannande`).
- Utan underlag gällde listans ordning, och där står Anthropic först i skriva, liten kodning, granskning, research och topp. FAKTA (`zeus_routing`; `supabase/migrations/038_leverantorer_installningar.sql:413–414`).
- En leverantör räknas som fungerande när den svarar på frågan om vilka modeller som finns. Det visar att nyckeln är giltig, inte att ett uppdrag går igenom. FAKTA (`zeus_secrets`: "modellistan svarade 200").
- Planen finns inte i huvudversionen. Den som arbetar ur repot, till exempel Zeus egen agent, kan inte läsa den där. FAKTA (PR #248 stängd utan merge; sökning i repot ger 0 träffar på etapperna).

### G2. Tre lås gynnar den som redan används, och två av dem går inte att öppna

- **Lås 1, listordningen.** Den driftsatta Växeln prövar modellerna i tabellens ordning och går bara vidare vid fel eller efter ett underkännande. FAKTA (driftsatt version 24, lika med ändring #704; `supabase/functions/vaxel/core.ts:473`).
- **Lås 2, sedan 9 nov 12:39.** Varje reservmodell och varje granskningsanrop kräver en rad i den tomma tabellen från G1. Svaret blir alltid nej. FAKTA (driftsatt `index.ts` rad 443–447; funktionen `zeus_modellanslutning_kandidat`; 0 rader). Effekten har inte hunnit synas, eftersom ingen reserv eller granskning har behövts sedan dess. ANTAGANDE om utfallet.
- **Lås 3, sedan 10 nov 16:24.** Databasens modellval kräver ett lyckat betalt anrop under de senaste 24 timmarna, för samma arbetsyta, uppgiftstyp och modell. FAKTA (`supabase/migrations/279_objektivt_modellval.sql:1–6` och `:83`).
- Det finns ingen väg att skaffa det första anropet. Återprovet köas bara för anslutningar som redan har felat, och den tabellen har 0 rader. FAKTA (funktionen `zeus_modellanslutning_koa`).
- Jag frågade den installerade rankningen två gånger. Klockan 06:50 var 2 av 66 kandidater valbara. Klockan 07:05, när det sista dygnsgamla kvittot hade gått ut, var 0 av 66 valbara, Anthropic inräknad. FAKTA (`zeus_modell_ranking`, läsfunktion).
- Zeus eget underlag förutsåg detta: "inga projektspecifika bygg-/klassa-kvitton påvisades", och nya förmågeprov anges som återstående. FAKTA (`docs/reviews/MODELLFORDELNING-PARALLELLITET-2026-11-09.md:18` och `:150`).
- Ändringen är dessutom halvt införd. Databasens del är installerad. Växelns del är mergad men inte driftsatt. FAKTA (delgranskning, 43 filer jämförda byte för byte).

### G3. Zeus har ingen egen motor. Framdriften ligger i chattsessioner och handgrepp

- Planen säger att samordnaren ska arbeta genom OpenAIs gränssnitt inne i Växeln. I verkligheten samordnar Codex som en chattsession utanför Zeus. FAKTA (PR #248, filen rad 19; `ROLLER.md:21`).
- Det som drev kedjan framåt var tre schemalagda Claude-pass, bland dem "Zeus roadmap: keep building". De stängdes av vid överlämningen till Codex 7 nov 16:40. FAKTA (`docs/zeus/LAGE.md:508–520`).
- Den senaste byggordern skapades 7 nov 07:05. Ingen har skapats sedan dess. FAKTA (`zeus_byggorder`).
- Codex egen automation går inte att kontrollera: "next_run_time=null och inga run_details". FAKTA (`LAGE.md:420`; upprepat i #143 den 11 nov).
- Molnet stängdes av med direkt SQL 10 nov 07:03, inför ett migreringsfönster. Migreringarna var klara 11 nov 00:07. Ingen har slagit på det igen. FAKTA (`zeus_installning_logg`, aktör "sql"; `LAGE.md:225–234`).
- Dagens arbete i #143 handlar om testfixturer i PR #673. Ingen av de sex senaste kommentarerna nämner att molnet ska slås på. FAKTA (#143).

### G4. Spärrarna saknar fungerande utväg, och kontrollagret skapar sitt eget arbete

- Ditt ja kunde inte verkställas 20 gånger. Exempel: frågan "Budgeten räcker inte" ställdes 10 gånger 5–6 nov. Du svarade "Ja, höj orderns budget till 100 kr". Resultatet blev att spärren nekar och att "ingen Zeus-funktion höjer en befintlig orders budget". Från 6 november höjer Zeus sådana budgetar själv (8 höjningar loggade; enligt beslutens egen text genom migrering 229). Migrering 222, som skulle ha verkställt ditt svar, är fortfarande inte installerad. FAKTA (`zeus_agarbeslut`; `agent_events`; `STATUS.json`).
- Polymorphic har stått i ett dödläge i tre dygn, se B05.
- Sedan 7 november har Zeus startat 161 utredningar av sina egna larm. 102 misslyckades. Larmen gäller mest att samordnaren har mergat eller installerat något. För migreringarna 272, 273 och 275 finns ditt ja registrerat, och larmet "kördes utan ägarens ja" gick ändå. Bristen är känd: larmet känner inte registret (`LAGE.md:527–528`). FAKTA (`zeus_utredning`, `zeus_arende`, `DRIFT_JA.json`).
- 91 % av Zeus loggade egna beslut är att öppna ett ärende eller en utredning om sig själv, 335 av 368. FAKTA (`zeus_sjalvandring`).
- Planens ordning följdes inte. Självbygget (etapp 5) startade 3 november och fyra leverantörer lades till 6 november, medan grinden för stabil drift står på 0 av 14 dygn. FAKTA (`zeus_byggplaner`, `zeus_providers`, `zeus_plan_grindar`).

### G5. "Klart" och "grönt" mäter aktivitet, inte levererat resultat

- 22 av 262 uppdrag med status klar bär ett underkännande eller ett stopp. Exempel: status klar med resultatet "PR #13 underkänd: CI är röd". FAKTA (`agent_tasks`).
- Beteendevakten visar grönt på alla sju kontroller i tre dygn. Beviset för kontrollen leverans lyder: 0 ordrar med fel, 0 godkända, 0 misslyckade. Inget händer, alltså inget fel. FAKTA (`zeus_beteendevakt_logg`).
- Grinden för din tid visas som uppfylld med mätvärdet 0 minuter. Tidsloggen har 0 rader. Planen säger att okänt aldrig får räknas som noll. FAKTA (`zeus_plan_grindar`, `zeus_tidslogg`; PR #248, filen rad 53).
- Pausen syns inte. Driftstatusen läser inte pausflaggan, och Kommandobryggan visar "Molnet startar vid behov". FAKTA (funktionen `zeus_driftstatus`; `sites-admin/v3/src/js/44-zeus-drift.js:30–40`). Inte kontrollerat i inloggat läge.
- Alla 27 byggorder granskades av en av de billigaste modellerna, Gemini Flash Lite. FAKTA (`zeus_byggorder`, `zeus_model_prices`).

### 3.1 Ett verkligt uppdrag, steg för steg

Polymorphic, byggplan version 5, del 1: "Skelett: storleksgräns som ström i nätläsningen". Alla tider 7 november.

| Steg | Vad hände | Bevis (FAKTA) |
|---|---|---|
| 1. Beställning | Planen godkänd 06:44, ordern skapad 06:44:53 | `zeus_byggplaner`, `zeus_byggorder` (order `da40da64`) |
| 2. Förbedömning | Klassad som kod med låg svårighet | `zeus_byggorder.valmotivering`; `cloud/forbedomning.py:136` |
| 3. Modellval | 06:45:40: Anthropic Sonnet, "billigast per godkänt resultat", prognos 1,56 kr | `zeus_byggorder.vald_at` |
| 4. Utskick | Via Växeln till Anthropic | `zeus_vaxel_log`; `worker_v1_2.py:2636` |
| 5. Svar | Kod levererad som PR 14 i projektets repo | `zeus_byggorder.pr_nummer` |
| **6. Verifiering** | **Underkänd 06:50: "CI är röd: test: failure". Här bryts kedjan första gången** | `zeus_forsok` (rad 2338) |
| 7. Omförsök | PR 15 underkänd 06:57 och PR 16 underkänd 07:05, med samma fel | `zeus_forsok` (2339, 2340) |
| **8. Annan leverantör** | **Ordern gick till Kimi efter 07:05. Två försök, båda "miljöfel" (07:11 och 07:19). Andra brottet** | `zeus_forsok` (2341, 2342) |
| 9. Statusbyte | Ordern stoppad | `zeus_byggorder` (order `cb4dab96`) |
| 10. Rapport till dig | Stoppvakten frågade 07:20. Du svarade nej 07:38 | `zeus_agarbeslut` |
| **11. Nästa steg** | **Frågan "Projektet har inget nästa steg" ställdes 8, 9 och 10 nov. Du svarade ja. Resultatet blev "misslyckad" alla tre gångerna. Tredje brottet** | `zeus_agarbeslut` |

Samma testfel finns i sex PR:er (11–16), från tre olika modeller och två olika order, varav en gällde en ren inventering. ANTAGANDE: testet är rött redan i projektets huvudversion, så ingen byggare kan bli godkänd. Kunde inte verifieras eftersom jag inte når projektrepot.

### 3.2 Utskick per leverantör

Andelen avser novembers 199 uppdrag i Växelns logg. Ett uppdrag kan ha använt flera leverantörer.

| Leverantör | Nyckel giltig | Krediter | Anropas den? | Vad som hände | Andel |
|---|---|---|---|---|---|
| Anthropic | Ja, 8 nov | Ja, 1 952 betalda anrop | Ja | 6 avvisade anrop 10 nov (HTTP 400). 3 anrop med okänt utfall, 35 kr | 74 % |
| Gemini via Vertex (EU) | Ja, 8 nov | Ja, 742 anrop | Ja. I november bara små uppgifter: klassning, sammanfattning och granskning | 10 tidsgränser i oktober | 13 % |
| Mistral | Ja, i 2 av 5 arbetsytor | Ja, 84 anrop | Ja | 13 gånger "för många anrop" (HTTP 429) 8 nov. 37 hoppade: nyckeln saknades eller leverantören var inte tillåten i arbetsytan | 7 % |
| Kimi via Moonshot | Ja, 8 nov | Ja, 113 anrop | Ja | 0 godkända byggen av 19 försök. 8 anrop med okänt utfall, 34 kr | 3 % |
| OpenAI | Ja, 8 nov | Kunde inte verifieras | 16 riktiga anrop 7 nov | Alla 16 avvisades (HTTP 400). 8 hoppades över före utskick | 0 % |
| Gemini via AI Studio | Ja, 8 nov | Kunde inte verifieras | Aldrig | 751 försök hoppades över. Koden saknades till 7 nov, därefter aldrig vald | 0 % |
| Kimi via DeepInfra och Nebius | Ja, 8 nov | Kunde inte verifieras | Aldrig | Växeln saknar kod för dem | 0 % |
| DeepSeek | Saldot slut i huvudarbetsytan | Nej, HTTP 402 | 1 anrop | Avvisat: saldo saknas | 0 % |
| Xiaomi MiMo | Ja, 8 nov | Kunde inte verifieras | Aldrig | – | 0 % |
| Codex, Claude Code, Jules | – | – | Aldrig | Katalogposter utan kod | 0 % |

Källa (FAKTA): `zeus_vaxel_log`, `zeus_secrets`, `zeus_forsok`, `zeus_modell_ranking`.

**Varför just OpenAI faller.** Växeln talar OpenAIs äldre gränssnitt. OpenAIs mellan- och toppmodeller kräver det nyare för att använda verktyg, och nästan allt agentarbete använder verktyg. FAKTA (`core.ts:782–789` och `:857–858`). Databasen markerar därför OpenAIs mellan- och toppmodell som oförenliga med verktyg i varje klass. Bristen står i överlämningen 7 november: "Responses API-adapter för OpenAI saknas" (`LAGE.md:525–526`). Planen krävde att vägen lagades i etapp 1.

**Kimi är inte rättvist prövad.** 17 av 19 försök föll på Zeus egna fel: 9 miljöfel, 6 budgetspärrar och 2 kostnadstak. Bara ett nådde granskning. Statistiken säger ändå 1 godkänt av 50, vilket ger Kimi en förväntad kostnad på 180 kr per godkänt resultat. FAKTA (`zeus_forsok`, `zeus_modell_ranking`). I Zeus prislista är Kimi dessutom dyrare än Sonnet. FAKTA (`zeus_model_prices`: 33 och 165 kr mot 22 och 110 kr).

---

## 4. Register över brister

Arbetsmängden är min GISSNING och avser byggtid. Kalendertiden blir längre så länge varje migrering kräver ditt ja.

### Kritiska

**B01. Molnet är avstängt och ingen äger att slå på det**
- Bevis (FAKTA): inställningen `exekverare.molnet` är falsk sedan 10 nov 07:03. 144 hälsoprov i rad visar hindret "molnet_av". 30 uppdrag ligger i kö. Senaste körningen startade 10 nov 07:00. Växeln har inte anropats sedan 10 nov 08:03.
- Grundorsak: G3.
- Konsekvens: ingenting utförs, inte heller dagens import av Mingle.
- Insats: töm kön enligt B07 och slå sedan på molnet. Lägg till larm när molnet är av och kön inte är tom.
- Arbetsmängd: 1–2 timmar, plus en halv dag för larmet.
- Beroenden: B07 först, annars körs 27 utredningar.
- Löst när: hälsoprovet saknar hinder, en ny körning har status klar och kön krymper utan handgrepp.

**B02. Regeln om 24 timmar låser ute alla modeller efter ett dygns stillestånd**
- Bevis (FAKTA): `279_objektivt_modellval.sql:1–6` och `:83`. Rankningen gav 0 valbara av 66 klockan 07:05. Byggorder hamnar då i "Teknisk väntan: inget färskt verifierat rollkvitto" (`:579–585`).
- Grundorsak: G1 och G2.
- Konsekvens: inget bygge kan starta, även med molnet på. ANTAGANDE om utfallet, eftersom inget bygge har prövats sedan installationen.
- Insats: ersätt kravet med ett dagligt automatiskt prov per leverantör (se 5.1), eller ta bort kravet.
- Arbetsmängd: 3–5 dagar tillsammans med B04.
- Beroenden: B04, som ger startvägen.
- Löst när: rankningen visar minst två valbara leverantörer per klass efter 48 timmar utan andra uppdrag.

**B03. Ändringen är halvt införd: databasen har den nya regeln, Växeln den gamla**
- Bevis (FAKTA): Växeln version 24 driftsattes 10 nov 05:40 och är identisk med ändring #704. Urvalskoden i #699 mergades 07:02 och finns inte i drift. Databasdelen installerades 16:24.
- Grundorsak: G3. Två delar av samma ändring infördes med olika handgrepp.
- Konsekvens: två olika urvalsregler samtidigt. **Varning:** driftsätts #699 som den är stoppas alla anrop, även till Anthropic, med svaret "ingen kandidat har verifierad förmåga" (`supabase/functions/vaxel/index.ts:391–441`). ANTAGANDE om utfallet.
- Insats: driftsätt inte #699 förrän B02 har en startväg. Inför sedan båda delarna i samma steg.
- Arbetsmängd: en halv dag efter B02.
- Beroenden: B02 och B04.
- Löst när: den driftsatta koden är identisk med huvudversionen och ett uppdrag går igenom.

**B04. Det saknas ett prov per leverantör, och tabellen för godkända modeller är tom**
- Bevis (FAKTA): `docs/PLAN.md:69` och `:162`. `zeus_modell_godkannande` har 0 rader. Den driftsatta Växeln nekar varje reservmodell och varje granskningsanrop utan en sådan rad (rad 443–447).
- Grundorsak: G1.
- Konsekvens: bara den modell som står först kan användas. Granskningen kan inte köras alls. ANTAGANDE om utfallet, inte observerat sedan 9 nov.
- Insats: bygg en liten provbänk med tre till fem uppgifter per klass och automatisk rättning. Kör den per leverantör genom den riktiga kedjan och låt resultatet fylla tabellen.
- Arbetsmängd: 3–5 dagar.
- Beroenden: B01, eftersom proven körs i molnet.
- Löst när: tabellen har rader för minst två leverantörer per klass, skapade av ett schemalagt jobb.

**B05. Polymorphic står i ett dödläge**
- Bevis (FAKTA): tre frågor ("Projektet har inget nästa steg", 8, 9 och 10 nov), ditt ja, och resultatet "zeus_spärr: inget planeringsuppdrag lades: … baslinje väntar på ägarens Proceed eller Adjust (237)". Baslinjerapporten har misslyckats i sex omgångar. Omgång 6 läste 272 148 token (modellens räkneenhet för text), slog i taket 16 000 för svaret och sparade ingen rapport (`LAGE.md:178–188`).
- Grundorsak: G4.
- Konsekvens: projektet kan inte planeras. Du får samma fråga varje dygn.
- Insats: ditt beslut. Antingen häver du baslinjekravet för Polymorphic, eller så skrivs rapporten i delar, eller så fryses projektet.
- Arbetsmängd: 0 om det fryses, annars 1–2 dagar.
- Beroenden: ditt beslut. B01 om rapporten ska köras.
- Löst när: ett ja på frågan ger ett planeringsuppdrag, eller projektet har status pausat och frågan upphör.

**B06. Zeus bygger inte. Chattsessioner bygger Zeus**
- Bevis (FAKTA): 7 av 259 PR:er kommer från Zeus egen byggare. 1 av 175 sammanslagningar gick genom Zeus egen verkställare. 76 sammanslagningar har gjorts sedan den senaste byggordern, ingen i en produkt. De tre drivande passen stängdes av 7 nov 16:40.
- Grundorsak: G3.
- Konsekvens: framdriften beror på vilken chatt som är öppen och vad den råkar arbeta med.
- Insats: byggstopp för nya styrfunktioner tills åtgärderna i 5.1 är bevisade. Ett schemalagt jobb i databasen ska skapa nästa order, inte en chatt.
- Arbetsmängd: 1–2 dagar för jobbet. Byggstoppet är ett beslut.
- Beroenden: B01–B04.
- Löst när: en byggorder skapas, byggs, verifieras och rapporteras ett dygn då ingen chattsession är igång.

### Höga

**B07. Zeus utreder sig själv**
- Bevis (FAKTA): 161 utredningar sedan 7 nov, 102 misslyckade, kostnad 121 kr. 27 ligger i kö, varav 26 skapades efter att molnet stängts av. Typfallet är "Merge utan leveranskvitto: PR #…".
- Grundorsak: G4. Larmen känner inte igen ett ja som har getts i chatten (`LAGE.md:527–528`).
- Konsekvens: kön fylls, pengar går åt och inget rättas.
- Insats: stäng av automatiska utredningar för merge- och migreringslarm. Avfärda de 27 i kön.
- Arbetsmängd: 1–2 timmar om det går med en inställning, annars en halv dag.
- Beroenden: inga.
- Löst när: inga nya utredningsuppdrag skapas under 24 timmar.

**B08. Larm som ingen åtgärdar**
- Bevis (FAKTA): 69 mergeärenden och 12 migreringsärenden är öppna eller pågår, och 5 beteendelarm är öppna, bland dem "Samma röda CI-jobb i flera ordrar" och "Ingen godkänd leverans på 24 timmar". Nästan alla bär texten "Utredd 2 gånger utan resultat; står kvar som loggat ärende".
- Grundorsak: G4 och G5.
- Konsekvens: verkliga fel drunknar i brus.
- Insats: stäng mergeärendena i klump efter ditt beslut. Behåll de fem beteendelarmen och ge dem en namngiven ägare.
- Arbetsmängd: en halv dag.
- Beroenden: B07, annars skapas nya.
- Löst när: listan över öppna ärenden innehåller bara sådant någon arbetar med.

**B09. Pausen och stillaståendet syns inte**
- Bevis (FAKTA): `zeus_driftstatus` läser inte pausflaggan. Kommandobryggan visar "Molnet startar vid behov" så länge arbetaren är påslagen (`44-zeus-drift.js:30–40`). Beteendevakten är grön. Hälsoprovet flaggar inte försummelse när molnet är av.
- Grundorsak: G5.
- Konsekvens: du kan inte se att systemet står.
- Insats: en rad överst i Kommandobryggan med molnets läge, antal uppdrag i kö och senaste godkända leverans.
- Arbetsmängd: 1 dag.
- Beroenden: inga.
- Löst när: sidan visar "Avstängt sedan …" när flaggan är av.

**B10. Nattens självtester är röda och blir rödare**
- Bevis (FAKTA): 7 nov 985 av 985. 8 nov 1 162 av 1 224. 9 nov 1 174 av 1 238. 10 nov 1 187 av 1 274. 11 nov avbröts körningen av en tidsgräns. 0 stabila dygn av 17.
- Grundorsak: G4. Testerna beror på driftens läge.
- Konsekvens: etapp 0 kan inte passeras, och röda tester har slutat betyda något.
- Insats: pågår delvis i PR #673. Avgör om grinden ska gälla eller strykas.
- Arbetsmängd: okänd, kunde inte bedömas.
- Beroenden: PR #673.
- Löst när: tre nätter i rad är helt gröna.

**B11. Leverantörer är aktiverade på papper**
- Bevis (FAKTA): DeepInfra och Nebius är "aktiva" utan kod i Växeln. DeepSeek saknar saldo. MiMo och AI Studio har aldrig anropats. I huvudarbetsytan ligger nio avvisade nycklar kvar som aktiva. Nyckelkontrollen gick senast 8 nov.
- Grundorsak: G1.
- Konsekvens: listan över leverantörer säger mer än systemet kan.
- Insats: ta bort allt ur routingen som inte har klarat provbänken. Rensa döda nycklar.
- Arbetsmängd: en halv dag.
- Beroenden: B04.
- Löst när: varje rad i routingen har ett godkänt prov som är högst sju dagar gammalt.

**B12. OpenAI kan inte användas för arbete med verktyg**
- Bevis (FAKTA): 16 anrop avvisade och 8 överhoppade 7 nov. `core.ts:857–858`. 32 utredningar låstes till OpenAI och misslyckades.
- Grundorsak: G1.
- Konsekvens: OpenAI kan bara användas för den minsta modellen, i klassning och sammanfattning.
- Insats: ditt beslut. Antingen byggs kopplingen till OpenAIs nyare gränssnitt, eller så tas OpenAI bort ur verktygsklasserna.
- Arbetsmängd: 2–4 dagar för kopplingen.
- Beroenden: ditt beslut och B04.
- Löst när: OpenAI klarar provbänken i klassen liten kodning.

**B13. Samma röda test fäller alla byggare i Polymorphic**
- Bevis (FAKTA): PR 11–16 har alla "test: failure", med Opus, Kimi och Sonnet. Beteendelarmet "Samma röda CI-jobb i flera ordrar" har löst ut 19 gånger.
- Grundorsak: ANTAGANDE, testet är rött i huvudversionen. Kunde inte verifieras.
- Konsekvens: sex betalda försök som inte kunde lyckas.
- Insats: kontrollera att projektets huvudversion är grön innan en order skapas.
- Arbetsmängd: en halv dag.
- Beroenden: åtkomst till projektrepot.
- Löst när: en tom ändring ger grönt i projektets kontroll.

**B14. Ditt ja kan inte verkställas**
- Bevis (FAKTA): 20 beslut har status misslyckad. Två ja väntar overkställda: baslinjen för Polymorphic (9 nov) och kvalitetsprovet för 282 (10 nov). Din kommentar 5 nov: "Denna har du redan fått svar på".
- Grundorsak: G4.
- Konsekvens: beslutskön tappar sitt värde och frågorna flyttar till chatten.
- Insats: en fråga får bara ställas om åtgärden för ja finns i drift. Samma fråga får inte ställas två gånger.
- Arbetsmängd: 1 dag.
- Beroenden: inga.
- Löst när: inga nya beslut får status misslyckad under två veckor.

**B15. "Klart" betyder inte godkänt**
- Bevis (FAKTA): 22 av 262 uppdrag med status klar bär "inte godkänd i verifieringen", ett underkänt resultat eller "Bygget stoppades". Granskaren var Gemini Flash Lite, en av de billigaste modellerna, i alla 27 order.
- Grundorsak: G5.
- Konsekvens: siffror över klara uppdrag överdriver.
- Insats: skilj "avslutat" från "godkänt" i visningen. Ditt beslut om vilken modell som ska granska.
- Arbetsmängd: 1 dag.
- Beroenden: inga.
- Löst när: översikten visar antal godkända leveranser, inte antal avslutade uppdrag.

**B16. Beslutet om autonomi gäller inte i praktiken**
- Bevis (FAKTA): `AUTONOMI.md:22` mot `LAGE.md:5` ("Tobias uttryckliga merge-/driftorder"), och #143 den 11 nov, där en provgren för 0,013 dollar i timmen väntade på ditt ja. Automatisk merge och drift är parkerade.
- Grundorsak: G4. Senare regler har tagit tillbaka beslutet utan att det sagts.
- Konsekvens: du är flaskhalsen i varje steg, tvärtemot målet om fem timmar i veckan.
- Insats: ditt beslut, se avsnitt 7.
- Arbetsmängd: ett beslut, sedan 1 dag för att skriva om reglerna.
- Beroenden: B18.
- Löst när: styrdokumenten säger en sak och driften följer den.

**B17. Tillstånd finns i chatten, inte i databasen**
- Bevis (FAKTA): alla 27 poster i registret över dina ja till drift (`supabase/migrations/DRIFT_JA.json`) anger chatten som källa. En av dem lyder "Återgivet av koordinatorn; den ursprungliga formuleringen är inte sparad ordagrant". I posten för 277 fick ett PR-nummer rättas i efterhand: ordern sa 698, det som avsågs var 696. Kommentarerna i #143 skrivs från ditt eget GitHub-konto, så det går inte att skilja dig från en assistent (`docs/SAMARBETE.md:153`). Claudes pass och Codex automation ligger i respektive tjänst. Artefakten "Zeus läge" är "EJ ÖVERTAGEN / INAKTUELL" (`LAGE.md:427`). Det här granskningsuppdraget gavs bara i chatten.
- Grundorsak: G3.
- Konsekvens: det går inte att se i efterhand vem som sa eller gjorde vad. Vid ett byte av assistent försvinner drivkraften.
- Insats: egna konton för assistenterna. Dina beslut ges bara i beslutskön.
- Arbetsmängd: 1 dag, plus dina handgrepp för kontona.
- Beroenden: B14, så att beslutskön går att lita på.
- Löst när: en kommentar från en assistent syns som assistentens, och varje ja till drift finns som en rad i beslutskön.

**B18. Styrningen går inte att följa: planen ligger utanför repot och dokumenten säger emot varandra**
- Bevis (FAKTA): avsnitt 2.5. Den bindande planen är inte införd (PR #248). Sju dokument gör anspråk på att gälla först. Claude och Codex läser motsatta regler om kunddata. Zeus egen agent läser inaktuella roller. Före varje uppdrag ska en assistent läsa 2 868 rader i elva filer, varav 885 i `docs/LESSONS.md`.
- Grundorsak: G1 och G4. Nya beslut läggs ovanpå gamla i stället för att ersätta dem.
- Konsekvens: varje assistent tolkar på sitt sätt, och planens ordning följs inte.
- Insats: för in planen i repot, om den ska gälla. Ett styrdokument på högst två sidor. Äldre text till arkiv.
- Arbetsmängd: 1–2 dagar.
- Beroenden: ditt beslut om planen fortfarande gäller.
- Löst när: `README.md` och `STATUS.json` säger samma sak, och ett enda dokument anger vad som gäller först.

### Medel

**B19. Din tid mäts inte**
- Bevis (FAKTA): `zeus_tidslogg` har 0 rader. Grinden visas som uppfylld.
- Grundorsak: G5.
- Konsekvens: det viktigaste villkoret i planen är omätt.
- Insats: visa grinden som okänd när inget är loggat.
- Arbetsmängd: 2 timmar.
- Beroenden: inga.
- Löst när: grinden visar okänt utan loggade minuter.

**B20. Pengar med okänt utfall**
- Bevis (FAKTA): 11 anrop för 68,97 kr har status osäker och väntar på manuell avstämning.
- Grundorsak: anrop som avbröts utan svar från leverantören. ANTAGANDE.
- Konsekvens: månadens kostnad är inte exakt känd.
- Insats: stäm av mot leverantörernas fakturor.
- Arbetsmängd: 1–2 timmar för dig.
- Beroenden: åtkomst till leverantörernas konton.
- Löst när: inga rader har status osäker.

**B21. Portföljen finns inte i Zeus**
- Bevis (FAKTA): arbetsytorna Refraim, Aurefold och Mingle har budget 0 kr, Växeln av och 0 uppdrag. Uppdragskön tar bara arbetsytan zeus (`zeus_moln_nasta_uppdrag`).
- Grundorsak: G1. Etapp 2 har inte börjat på riktigt.
- Konsekvens: "alla mina projekt" är i praktiken ett experiment och Zeus självt.
- Insats: ditt beslut om vilka projekt som ska in, efter att 5.1 är bevisat.
- Arbetsmängd: per projekt enligt planens etapp 2, kunde inte bedömas.
- Beroenden: 5.1.
- Löst när: ett importerat projekt har en godkänd baslinje.

### Låga

**B22. Produktionens arbetsflöde heter "manual takeover test"**
- Bevis (FAKTA): namnet i `.github/workflows/zeus-cloud-run.yml`. Fyra av de åtta senaste körningarna är röda.
- Grundorsak: G5. Konsekvens: röda körningar ser ut som prov.
- Insats: byt namn och utred de röda. Arbetsmängd: en halv dag. Beroenden: filen står på listan över skyddade filer, så ändringen kräver ditt ja.
- Löst när: namnet beskriver produktion och de senaste tio körningarna är gröna eller förklarade.

**B23. Kommandobryggans sida nås utan inloggning hos Vercel**
- Bevis (FAKTA): HTTP 200 utan inloggning, trots att `CLAUDE.md` säger att Vercel-inloggning krävs. Den gamla adminsidan svarar också.
- Grundorsak: kunde inte verifieras utan åtkomst till Vercel. Konsekvens: data ligger bakom Supabase-inloggningen, men sidans kod är öppen.
- Insats: ditt beslut om sidan ska skyddas. Arbetsmängd: två timmar. Beroenden: B24.
- Löst när: adressen kräver inloggning, eller dokumentet rättas.

**B24. Vercel-anslutningen ser inga projekt**
- Bevis (FAKTA): 0 projekt i listan. Känt sedan 11 oktober (`docs/LESSONS.md:103`).
- Grundorsak: ANTAGANDE, projekten ligger i ett annat team än det anslutningen når. Konsekvens: ingen assistent kan läsa driftsättningar eller fel.
- Insats: ge läsrätt till rätt team. Arbetsmängd: ditt handgrepp. Beroenden: inga.
- Löst när: en assistent kan lista projektet och dess senaste driftsättning.

**B25. Det ursprungliga beställningsflödet är övergivet**
- Bevis (FAKTA): 8 beställningar, 1 levererad generalrepetition och 7 stoppade av dig. Den senaste 26 oktober (`zeus_bestallningar`).
- Grundorsak: G4. Ett nytt flöde byggdes ovanpå i stället för att ersätta det gamla. Konsekvens: två sätt att beställa, varav ett dött.
- Insats: frys. Arbetsmängd: ett beslut. Beroenden: inga.
- Löst när: Kommandobryggan visar ett enda sätt att beställa.

---

## 5. Åtgärdsplan

### 5.1 Minsta väg till ett uppdrag hos en annan leverantör, utan mänsklig hjälp

Det här är i praktiken etapp 0 och 1 i den bindande planen, de som hoppades över. Fem insatser, i den här ordningen. Uppskattningarna är GISSNING.

1. **Stäng av självutredningarna och töm kön (B07).** En till två timmar. Annars äts de första körningarna upp av 27 utredningar.
2. **Slå på molnet och visa dess läge (B01, B09).** En till två timmar för att slå på, en dag för visningen.
3. **Bygg provbänken (B04, B02).** Tre till fem dagar. Tre till fem små uppgifter per klass med automatisk rättning, körda dagligen per leverantör genom den riktiga kedjan. Resultatet ersätter både den tomma godkännandetabellen och regeln om 24 timmar. Kostnaden per körning bör ligga på ören till enstaka kronor.
4. **Inför Växelns och databasens urval i samma steg (B03).** En halv dag. Först efter punkt 3.
5. **Kör ett litet kodningsuppdrag i ett rent pilotprojekt (B13).** En halv till en dag. Använd repots egen projektmall och inte Polymorphic. Mallen har egna tester; kontrollera först att de är gröna. Lås uppdraget till en leverantör som inte är Anthropic.

Sammanlagt ungefär en till en och en halv veckas byggtid.

**Rekommenderad första leverantör:** Mistral eller Gemini via Vertex. Båda har fungerande kod, krediter och en verklig prisfördel. OpenAI kräver B12 först. Kimi är dyrare än Sonnet i Zeus egen prislista.

**Bevis på att det är löst:** ett uppdrag skapas av ett schemalagt jobb, byggs av en annan leverantör än Anthropic, blir godkänt av den automatiska kontrollen, byter status och syns som en rad i din rapport. Under tiden skriver ingen chattsession i repot eller databasen.

**Viktigaste risken:** punkt 4 före punkt 3 stoppar alla anrop, se B03.

### 5.2 Därefter

6. Beslut om Polymorphic (B05).
7. Regel för beslutskön: ingen fråga utan fungerande ja (B14).
8. Skilj avslutat från godkänt (B15).
9. Planen in i repot, ett kort styrdokument, rätta README (B18).
10. Koppling till OpenAI, om du vill ha OpenAI (B12).
11. Egna konton för assistenterna, och ja till drift bara i beslutskön (B17).
12. Nattens självtester gröna, eller stryk grinden (B10).
13. Ta in nästa riktiga projekt enligt planens etapp 2 (B21).

---

## 6. Ta bort eller frys

**Frys nu**

- Allt nytt arbete på styrning, kvitton och spärrar tills 5.1 är bevisat. Varje ny migrering ska svara på frågan om den för ett uppdrag närmare en leverans.
- Zeus självbygge. Planen säger att det ska vara avstängt tills det ger mätbart bättre resultat.
- Polymorphic, om du inte häver baslinjekravet. Projektets första byggplan säger själv att kundproblemet är obelagt (`zeus_byggplaner`, version 1).
- Idébevakningen. Alla åtta idéer som Zeus själv har föreslagit har avslagits (`zeus_ideer`).
- De tio parkerade PR:erna. Stäng dem slutgiltigt eller bestäm en ordning.

**Ta bort**

- De automatiska utredningarna av merge- och migreringslarm (B07).
- Ur routingen: Codex, Claude Code och Jules som katalogposter, DeepInfra och Nebius utan kod, DeepSeek utan saldo.
- De nio avvisade nycklarna i huvudarbetsytan.
- De 69 mergeärendena, efter ditt beslut.
- Den gamla adminsidan, om Kommandobryggan räcker.
- Funktionerna jev-prova och marknadsdata ur repot, eller driftsätt dem.
- Kravet att läsa `docs/HANDOFF.md`, som inte finns.

**Rör inte**

- Budgettaken och spärrarna i databasen. De är det som bevisligen fungerar.

---

## 7. Beslut som bara du kan fatta

1. Ska molnet slås på igen nu, efter att de 27 köade utredningarna har avfärdats?
2. Ska de automatiska utredningarna av merge- och migreringslarm stängas av tills vidare?
3. Ska allt nytt arbete på styrning och spärrar stoppas tills ett uppdrag har gått hela vägen hos en annan leverantör?
4. Gäller den bindande planen från 26 oktober fortfarande? Om ja: ska den föras in i repot (PR #248)?
5. Ska regeln om 24 timmar ersättas av ett dagligt prov per leverantör?
6. Ska OpenAI kopplas in på riktigt, för uppskattningsvis två till fyra dagars bygge? Om nej tas OpenAI bort ur verktygsklasserna.
7. Ska leverantörer som inte har klarat ett riktigt prov tas bort ur Växeln?
8. Ska Polymorphic frysas? Om nej: ska baslinjekravet hävas för det projektet?
9. Gäller ditt beslut från 5 november, att du inte ska behöva merga? Om ja ska automatisk merge och drift av lågriskändringar införas. Om nej ska `AUTONOMI.md` skrivas om.
10. Ska dina ja till drift bara kunna ges i beslutskön, inte i chatt?
11. Ska rollen granskare bemannas?
12. Ska assistenterna få egna GitHub-konton i stället för ditt?
13. Gäller taket 5 000 kr även Zeus egen cell? Dokumenten säger nej, driften säger ja.
14. Ska de 69 öppna mergeärendena stängas i klump?
15. Ska Vercel-anslutningen få läsrätt till rätt team?
16. Ska den här rapporten läggas in i repot och kvitteras i #143? Besvarad 11 november: ja.
