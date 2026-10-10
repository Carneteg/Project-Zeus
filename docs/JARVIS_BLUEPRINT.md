# JARVIS — Blueprint (v1.1, 2026-08-23)

Arkitekturplanen för att utveckla Zeus till ägarens Jarvis: en ständigt
lärande assistent som bygger säljbara produkter och stöttar ägaren — under
den bindande doktrinen **"Lär fritt, agera gatat"** (se ROADMAP). Detta
dokument är byggkartan: ett skelett som redan står, och sex lager som
byggs uppåt i ordning. Varje lager har syfte, komponenter, byggsteg,
grind och "klart när".

---

## Skelettet (L0 — står redan)

Chassit allt annat bultas fast i. Byggt, driftsatt, bevisat:

| Del | Vad | Var |
|---|---|---|
| Kontrollplan | tasks, events, approvals, schedules, skills, reports — RLS deny-by-default, kill switch | Supabase |
| Händer | desktop-agent (browser, UI-automation, run_shell, read/write_file) bakom semantisk säkerhetsgrind (GREEN/YELLOW/RED/BLOCKED) | PC |
| Transport | worker: claim/heartbeat/abort, approval-relä, skill-injektion, rapportsynk | PC |
| Kommandobrygga | admin: uppdrag, mallar, godkännanden, detaljer-tidslinje, scheman, skills-mastermind, rapporter | Vercel |
| Rytm | pg_cron-schemaläggare (server-side, oberoende av PC) + daglig Market Scout | Supabase |
| Doktrin | Lär fritt / agera gatat; mastermind för skills; secrets aldrig remote; självmodifiering blockerad | ROADMAP + safety_v2 |

**Regel för alla lager:** nya förmågor får aldrig försvaga L0:s grindar.
Kognition byggs fritt; varje ny aktuering går genom befintlig approval.

---

## Lagermodellen

```
            L6  FÖRUTSEENDE   "Sir, I took the liberty of drafting..."
            L5  NÄRVARO       brief, notiser, mobil, röst
            L4  HÄNDER++      hela byggkedjor, integrationer/combos
            L3  OMDÖME        värdering, prioritering, självrannsakan
            L2  MINNE         beslut, preferenser, projektläge, lärdomar
            L1  SINNEN        källor, API:er, produkttelemetri, kostnad
   ─────────────────────────────────────────────────────────────────
            L0  SKELETT       kontrollplan · grindar · admin · rytm
```

Princip: **bygg nedifrån.** Röst utan minne är en guldfisk; förutseende
utan omdöme är spam. Varje lager får sitt värde av lagret under.

---

## L1 — SINNEN (pågår)

*Jarvis ser världen och sina egna produkter.*

**Finns:** daglig scout (PH/HN/IH/GitHub + kombo-recept), WebSearch,
Zeus PC-browser, rapportsynk till admin.

**Bygg härnäst:**
1. **YouTube Data API** i scouten (metadata + transkript = "titta på" video).
   Kräver ägarens nyckel i .env. → mönster för Reddit/PH/GitHub-token sen.
2. **Produkttelemetri:** när en produkt säljer — daglig läsning
   av Roblox-statistik (spelare, sessionstid, retention) till en rapport.
   Egen tabell: `agent_metrics(product, metric, value, observed_at)`.
3. **Kostnadstelemetri:** tokens/kr per uppdrag → kolumn på agent_tasks,
   synlig i admin. Fabriken får en elmätare.
4. **Signalminne:** scoutens fynd sparas även STRUKTURERAT — tabell
   `agent_signals(topic, source, prob_build, effort, potential, edge,
   verdict, observed_at)` — inte bara som prosa i rapporter. Detta är förutsättningen
   för allt trend- och sambandsseende: mönster över veckor går bara att
   räkna på om signalerna är data. (Matar L3-syntesen och L6-triggers.)

**Grind:** allt i L1 är läsande (GREEN). Nya API-nycklar läggs av ägaren,
en tjänst i taget, minsta scope (Phase 6-regeln).
**Klart när:** Jarvis dagligen ser marknaden, sina produkter och sin egen
kostnad — utan att ägaren behöver mata honom.

## L2 — MINNE (största enskilda Jarvis-vinsten)

*Jarvis minns — beslut, preferenser, projektläge, lärdomar.*

**Bygg:**
1. Tabell `agent_memory(id, kind, content, project, source_task, status,
   created_at)` — kind: `decision | preference | fact | lesson | project_state`.
2. Agent-verktyg `remember(kind, content, project)` — förslag, inte skrivning:
   landar som status='proposed', ägaren godkänner i admin (mastermind för
   minnen, samma mönster som skills). Vissa kinds (lesson från retro) kan
   ägaren välja att auto-godkänna senare.
3. Worker injicerar relevanta minnen i prompten per uppdrag (projekt-match +
   senaste + viktade), som dagens skills-injektion.
4. Admin-kort "Minne": läs, godkänn, redigera, glöm. Ägaren ser alltid vad
   Jarvis minns — och kan radera.
5. *(Adopterat från kollegans PM-OS, 2026-08-24:)* **"Lär Jarvis"-ruta** i
   admin — ägaren skriver minnen direkt utan förslagssteg (ägaren ÄR
   masterminden), och **färskhetsdatum** på varje minne: gamla minnen på
   levande ämnen märks [STALE] och omprövas i retron i stället för att
   citeras som färska.

**Grind:** minnen är prompt-vägledning, aldrig auktoritet; kan inte sänka
klassningar. Ägaren kurerar.
**Klart när:** Jarvis refererar korrekt till tidigare beslut ("du avslog X
i september för att...") utan att ägaren påmint honom.

## L3 — OMDÖME & STRATEGI

*Jarvis bedömer, prioriterar, rannsakar sig själv — och ser SAMBANDEN:
inte projekt ett och ett, utan helheten mot marknaden, med en föreslagen
väg framåt (ägarens krav 2026-08-23).*

**Finns:** värderingsrubriken (sannolikhet % / effort / potential / vår
edge, BUILD/WATCH/SKIP), mastermind-flödet.

**Bygg:**
1. **Morgonbrief 07:30** (schemalagd): nattens verdicts, gårdagens utfall,
   väntande godkännanden, *förslag: dagens 4 timmar på X* — prioriterat mot
   ägarens metrik (försäljning) och projektläge (L2).
2. **Veckoretro (söndag):** Jarvis går igenom veckans uppdrag (utfall,
   kostnad ur L1), skriver lärdomar (→ L2 som proposed lessons), föreslår
   förbättringar som skills.
3. **Coach-läge** i briefen: ärliga observationer mot målen ("3 veckor
   features, 0 distribution — beslut eller glidning?"). Ton: rak, aldrig
   smickrande.
4. **Strategisk syntes — "Vägen framåt" (vecko/månadsvis):** Jarvis läser
   TVÄRS över allt han vet — signalhistoriken (L1.4: trender över veckor),
   produkttelemetrin, pipeline-läget, minnet (L2: ägarens beslut, kapacitet
   4h/dag, mål) — och letar SAMBAND: "tre BUILD-verdicts i samma nisch på
   två veckor + din Roblox-erfarenhet + låg konkurrens = detta är spåret";
   "marknaden svänger mot X, ditt projekt Y ligger rätt/fel mot det".
   Levererar en strategi-not: LÄGET (vad som händer på marknaden och i
   portföljen), SAMBANDEN (mönstren tvärs signalerna), och VÄGEN FRAMÅT —
   en huvudrekommendation med alternativ och trade-offs, aldrig bara en
   lista. Ägaren beslutar; Jarvis argumenterar.

**Grind:** omdöme producerar text och förslag — ren kognition, GREEN.
Strategin är en rekommendation, aldrig en omdirigering: den ändrar inga
scheman, uppdrag eller prioriteringar själv.
**Klart när:** ägaren fattar veckans viktigaste prioritering ur briefen i
stället för ur magkänslan, retro-lärdomar syns förbättra utfall — och
strategi-noten minst en gång har fått ägaren att BYTA spår med gott utfall
(det är beviset på att syntesen ser något ägaren inte såg själv).

## L4 — HÄNDER++ (verkstadschefen)

*Från verktygslåda till verkstad: Jarvis driver hela byggen.*

**Bygg:**
1. ~~**Pipeline-tavla** i admin~~ — **AVVECKLAD 2026-10-10**, ersatt av styrelsens portfölj med faser och trafikljus. Ursprunglig skiss: `agent_pipeline(id, name, stage, blueprint_ref,
   next_action, updated_at)` — stage: idé → blueprint → godkänd → bygge →
   test → redo → skeppad → säljer. BUILD-verdicts kan lyftas in med ett klick.
2. **MVP-byggare:** godkänd blueprint → långlöpande bygguppdrag: Zeus kodar
   (write_file inom WRITE_ALLOWLIST), testar, rapporterar dagligen till
   tavlan, flaggar ägarbeslut. Publicering/deploy förblir ägarens knapp.
3. **Combo-integrationer** (Phase 6-kedjan): godkänt recept → ägaren lägger
   nyckel → Zeus skriver limkod → körs gatat. En tjänst i taget.

**Grind:** oförändrade L0-grindar per handling; det nya är UTHÅLLIGHET
(många gatade steg i följd), inte ny makt. Commit/push, deploy, publicering:
alltid RED/ägare.
**Klart när:** en produkt går blueprint → "redo att publicera" med ägaren
inblandad endast vid beslut — och första produkten SÄLJER (metriken).

## L5 — NÄRVARO

*Jarvis finns där ägaren är — inte bara på en flik.*

**Bygg (i ordning):**
1. **Notiser:** mejl/push när approval/skill/minne väntat >30 min, och när
   briefen är klar. (pg_cron + mejl eller enkel push-tjänst.)
2. **Mobilpolerad admin** (den är nära redan — smärre CSS).
3. **Röst in:** röstmemo → transkribering (Whisper) → uppdrag i kön.
4. **Röst ut:** briefen som uppläst ljudfil.

**Grind:** notiser är utgående men till ÄGAREN själv — GREEN med
ägarens kanal konfigurerad en gång. Röst ändrar inget i behörigheter.
**Klart när:** en hel dag kan skötas från mobilen: brief → godkänn →
köa → läs rapport, utan att öppna datorn.

## L6 — FÖRUTSEENDE (kronan)

*Jarvis agerar innan frågan — men exekverar fortfarande ingenting.*

**Bygg (först när L1–L3 är stabila):**
1. **Mönstertriggers:** återkommande mönster i signalminnet (L1.4, 3+
   veckor) → färdig blueprint väntar i tavlan, oombedd. L6 är L3-syntesen
   som slutat vänta på sin schemalagda dag.
2. **Avvikelsevakt:** produktmetrik dippar (L1) → analys + åtgärdsförslag
   ligger klart i briefen morgonen efter.
3. **Beredskapsutkast:** kommande händelser (deadline, säsong) → utkast
   förberedda i förväg, märkta "på eget initiativ".

**Grind:** förutseende får FÖRBEREDA obegränsat (utkast, analyser,
blueprints) men aldrig exekvera; allt initiativ märks tydligt som sådant.
"I took the liberty of drafting" — aldrig "I already sent".
**Klart när:** ägaren regelbundet möts av färdiga underlag för saker han
ännu inte hunnit be om — och upplever det som stöd, inte brus.

---

## Milstolpar

| Milstolpe | Innehåll | Känsla |
|---|---|---|
| **J1 Stabschefen** | L1 klart + brief + retro (L3.1–2) + notiser (L5.1) | "Han öppnar och stänger min dag" |
| **J2 Strategen** | L2 komplett + coach-läge (L3.3) + strategisk syntes (L3.4, kräver några veckors signalhistorik) | "Han ser samband jag missar och pekar ut vägen" |
| **J3 Verkstadschefen** | L4: tavla + MVP-byggare + första combo | "Jag godkänner — han bygger" |
| **J4 Rösten** | L5 komplett | "Jag pratar med honom" |
| **J5 Förutseendet** | L6 | "Han ligger steget före" |

**Nästa konkreta steg:** ägarens tre TODO-punkter (nätverk, YouTube-nyckel,
PC-uppdatering) → sedan J1: morgonbrief först.

## Risker att vakta

1. **Skill/minnes-svällning** — injektionerna växer → grumlig, dyr prompt.
   Motmedel: kurera/pensionera; retro föreslår gallring.
2. **Ägar-flaskhalsen osynlig** — mastermind kräver att väntande syns.
   Motmedel: L5.1 notiser tidigt.
3. **Kostnadskryp** — fler loopar = fler tokens. Motmedel: L1.3 mätaren
   före fler loopar; billig modell för rutinsteg där det går.
4. **Prompt-injection via källor** — mer läsande = större yta. Motmedel:
   propose-don't-obey överallt (redan doktrin), grindarna i kod.
5. **Bygga uppåt för tidigt** — röst/förutseende före minne/omdöme ger
   demo-glans utan nytta. Motmedel: lagerordningen är bindande.
