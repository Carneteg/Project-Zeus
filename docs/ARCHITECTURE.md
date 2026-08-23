# Tekniken bakom Jarvis (v1.0, 2026-08-23)

Companion till JARVIS_BLUEPRINT.md: blueprinten säger VAD som byggs i
vilka lager — detta dokument säger HUR tekniken fungerar och varför den
är formad så. Skrivet för ägaren och för varje framtida session som ska
bygga vidare.

---

## De fem tekniska vadslagningarna (design bets)

**1. Databasen är nervsystemet.** Allt som händer är en RAD i Postgres
(Supabase): uppdrag, händelser, godkännanden, scheman, skills, rapporter —
snart signaler och minnen. Varje yta (admin, worker, agent, pg_cron) läser
och skriver bara rader. Detta ger tre saker gratis: (a) PC:n kan vara AV
och systemet lever ändå (schemat köar i molnet), (b) fullständig audit
utan extra kod (raderna ÄR loggen), (c) nya funktioner = ny tabell + kort
UI, aldrig ny infrastruktur.

**2. Dumma rör, smarta ändar.** Workern är en avsiktligt dum loop:
claima rad → kör agent → skriv rader. All intelligens ligger i
modellanropet; all AUKTORITET ligger i deterministisk kod (safety_v2).
Det gör systemet felsökbart: när något går snett är det antingen en rad
med fel innehåll eller en grind som sa nej — aldrig mystik i mitten.

**3. Säkerhet i kod, aldrig i prompt.** Grindarna (GREEN/YELLOW/RED/
BLOCKED) är Python-satser som körs FÖRE varje verktygsanrop. Ingen text
i världen — mål, webbsida, skill, minne — kan sänka en klassning,
eftersom klassningen inte läser instruktioner, den matchar mönster.
Prompten får därför vara fri och växande (lär fritt) utan att risken
växer (agera gatat).

**4. Git är kroppen.** Repot är sanningen för Zeus egen kod OCH för
produkterna (spelet via Rojo, admin via Vercel auto-deploy). En push är
en deploy. Det betyder också: varje förändring av Jarvis själv är
granskningsbar historia, och PC:n kan alltid återställas med en pull.

**5. Självförbättring är DATA som ändras, inte KOD som ändras.** Zeus
kärnkod är skrivskyddad för Zeus (BLOCKED). Det som växer är rader:
godkända skills, minnen, signaler, lärdomar. Läraren är modellen,
biblioteket är databasen, grindvakten är du. Därför kan förmågan växa
obegränsat utan att systemet någonsin kan "rymma".

---

## Anatomin

```
   DIG ──────────── admin (Vercel, statisk SPA + RLS-auth) ─────────┐
                       │  läser/skriver rader                        │
                       ▼                                             │
   MOLNET          SUPABASE (Postgres = nervsystemet)                │
                   tasks · events · approvals · schedules ·          │
                   skills · reports · [signals · memory · metrics]   │
                       │            ▲          pg_cron = hjärtslag   │
        claim/heartbeat│            │ rader (events, reports,        │
                       ▼            │  proposals, status)            │
   PC:N            WORKER (dum loop, .env = enda nyckelplatsen)      │
                       │ goal + skills/minnen in                     │
                       ▼                                             │
                   AGENT = hjärnan (LLM-loop OBSERVE→REASON→ACT→     │
                   VERIFY, separat verifierare)                      │
                       │ varje verktygsanrop                         │
                       ▼                                             │
                   SAFETY_V2 = ryggmärgsreflexen (deterministisk     │
                   kod: GREEN kör · RED väntar på dig ◄──────────────┘
                   · BLOCKED aldrig)
                       ▼
                   HÄNDER: browser · UI-automation · run_shell ·
                   read/write_file · propose_skill
```

- **Hjärnan** ser varje steg: skärmdump + UI-träd + historik + task-state,
  och väljer ETT verktyg. En SEPARAT modellkörning verifierar att målet
  faktiskt är uppnått innan uppdraget får avslutas (misstro som design).
- **Hjärtslaget**: pg_cron var 15:e minut (scheman → köade uppdrag),
  workerns poll-loop var ~5:e sekund (kö → körning), admin-refresh var
  5:e sekund (rader → skärm). Allt är polling — enkelt, robust, och
  latensen (sekunder–minuter) är rätt trade-off för en Jarvis som jobbar
  i timmar, inte millisekunder.

## Prompt-löpbandet (här bor "lärandet" fysiskt)

Varje uppdrag monteras ihop i ordning:

```
SYSTEM_INSTRUCTIONS (fast; trust boundary, regler)
+ ADOPTED SKILLS      (godkända rader ur agent_skills)
+ [MINNEN]            (kommande: godkända rader ur agent_memory,
                       filtrerade på projekt + relevans)
+ USER GOAL — as DATA (målet är data, aldrig auktoritet)
+ UI-träd + historik + task-state + skärmdump
```

Att "Jarvis lär sig" betyder tekniskt: **en ny godkänd rad hamnar i
sektion 2 eller 3.** Koden är identisk igår och imorgon. Det är hela
tricket — och därför är gallring (pensionera skills/minnen) lika viktigt
som inlärning: löpbandet får inte bli långt och grumligt.

## Mastermind-primitiven (den återanvändbara byggstenen)

Ett mönster, många användningar:

```
tabell(..., status: proposed→approved/rejected/retired)
→ agenten FÖRESLÅR (inert rad)
→ admin-kort visar HELA innehållet → du beslutar
→ godkända rader INJICERAS i framtida arbete
```

Skills använder den idag. Minnen (L2) är samma primitiv med annat
innehåll. Kombo-recept är den + en nyckel från dig. Retro-lärdomar är
den med (valbart) auto-godkännande. **Ny Jarvis-förmåga ≈ ny instans av
primitiven** — därför går varje nytt lager snabbare att bygga än det
förra.

## Så byggs de kommande lagren, tekniskt

- **Signaler (L1.4):** scouten avslutar redan med strukturerad summary;
  steget är ett `record_signal`-verktyg (GREEN, inert data) eller
  worker-parsning → rader i agent_signals. Trender blir därmed SQL
  (`group by topic, week`), inte prompt-arkeologi.
- **Kostnadsmätare (L1.3):** modellsvaret innehåller token-räkning;
  workern summerar per uppdrag → kolumn på agent_tasks → admin visar.
- **Morgonbrief/retro/syntes (L3):** schemalagda uppdrag vars prompt
  FÖR-DIGERERAS i SQL — aggregat och toppurval ur signals/metrics/tasks,
  inte rådumpar. Poängen: syntesen läser sammanfattningar som databasen
  räknat fram, så den blir billig och skarp i stället för dyr och grumlig.
- **Minne (L2):** mastermind-primitiven + injektion med enkel relevans
  (projekt-match + senaste + kind-viktning). Ingen vektorsökning förrän
  volymen kräver det — YAGNI.
- **Notiser (L5.1):** pg_cron-jobb som räknar väntande rader äldre än
  30 min → mejl (t.ex. Resend, en nyckel, minsta scope). Ingen ny server.
- **Telemetri (L1.2):** Roblox Open Cloud API läses schemalagt → rader i
  agent_metrics → briefen och avvikelsevakten (L6.2) läser aggregat.

## Kostnadsmodellen (ärligt)

Dyrast är desktop-loopens VISION (skärmdump per steg). Därför:
1. Research/scout-arbete går via textvägar där det går (browser_state är
   text, API:er är text) — vision bara när skärmen faktiskt behövs.
2. L1.3-mätaren byggs FÖRE fler loopar — inga nya vanor utan prislapp.
3. Modell-nivåer senare: billig modell för rutinsteg, dyr för beslut.
Budgetregeln: en daglig loop ska kosta kronor, inte tior.

## Kända svagheter (medvetna skulder)

1. **En PC = en exekveringspunkt.** Är den av körs inget (köerna väntar
   dock snällt). Acceptabelt nu; molnworker för RENA molnjobb (brief,
   syntes — ingen desktop behövs) är den naturliga avlastningen senare.
2. **En modelleverantör** i agent-loopen. Abstraktionen är tunn
   (ett anrop); byte/tiering är en eftermiddag när det behövs.
3. **Inga automatiska tester** på worker/agent — kompilering + verklig
   drift är dagens testsvit. Retro-loopen (L3.2) är tänkt att fånga
   regressionerna tills riktiga tester motiverar sin kostnad.
4. **Rapportsynk bara vid uppdrag** — filer ändrade utanför uppdrag (t.ex.
   git pull) syns inte i admin förrän nästa körning. Känd, låg smärta.
5. **Polling-latens** — sekunder till minuter. Rätt för Jarvis-arbete;
   fel dag att bygga realtid av stolthet.

## Varför detta håller för visionen

Strategen (J2) är SQL-aggregat + ett schemalagt uppdrag. Verkstadschefen
(J3) är befintliga grindar + uthållighet + en tavla. Rösten (J4) är två
API-anrop i kanterna. Förutseendet (J5) är syntesen utan schema. **Inget
lager kräver ny arkitektur — bara fler rader, fler scheman och fler
instanser av mastermind-primitiven.** Det är testet på att skelettet är
rätt: framtiden ser ut som mer av samma, inte som en ombyggnad.
