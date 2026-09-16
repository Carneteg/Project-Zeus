# Tobias — TODO (ägarens lista)

*Uppdaterad 2026-08-23. Synkas till admin ("Rapporter & utkast") vid ändring.*

## Gör själv (kräver dig)

- [ ] **Skapa kaj-projektet i Vercel** (2 min, samma konto som kör
  project-zeus-admin): vercel.com → Add New… → Project → importera
  `Carneteg/Project-Zeus` → namn `project-zeus-ship` → **Root Directory:
  Edit → välj `ship`** → Framework: Other, ingen build command → Deploy.
  Klart när `https://project-zeus-ship.vercel.app` visar "Zeus —
  skeppningskaj". (Obs: Claude-sessionens Vercel-koppling pekar på ett
  annat/tomt Vercel-konto — kolla om ett halvfärdigt "project-zeus-ship"
  dykt upp där du inte känner igen det, och ta i så fall bort det.)

- [ ] **Anthropic-nyckel i .env** — plattformen bytte från OpenAI till Claude
  2026-08-27. Lägg `ANTHROPIC_API_KEY=...` i PC:ns `.env`
  (console.anthropic.com → API keys). `OPENAI_API_KEY` används inte längre
  av agenten. Priser för kronor-mätaren: Claude Opus 5 kostar $5 per 1M
  in-tokens och $25 per 1M ut-tokens.

- [ ] **Nätverksåtkomst för Claude-sessionen** — claude.ai/code → MOLN-IKONEN
  med miljönamnet i raden ovanför meddelanderutan (inget kugghjul) → redigera
  → Network access → **Full** (eller Custom + facebook.com, reddit.com,
  news.ycombinator.com, producthunt.com, indiehackers.com).
- [x] **YouTube Data API-nyckel** — nyckeln finns. Lägg `YOUTUBE_API_KEY=...`
  i PC:ns `.env` (begränsa den till YouTube Data API v3 i Google Cloud).
  Videovärderingen är byggd: verktyget `youtube_lookup` hämtar visningar,
  ålder och kanal, och scouten kollar traktion innan den sätter potential.
  Workerns startbanner visar `YouTube-värdering: PÅ` när nyckeln läses.
- [ ] **Instagram-nycklar i .env** (aktiverar `instagram_lookup` — traktion
  för Instagram-konton, byggt 2026-08-27 på ägarens begäran; cookie-baserade
  Instagram-MCP:er valdes AKTIVT bort — en sessionid är hela kontot):
  1. Instagram-appen → Inställningar → Kontotyp och verktyg → **Växla till
     proffskonto** (Creator räcker). Gratis, går att byta tillbaka.
  2. Koppla kontot till en Facebook-sida (skapa en tom sida om du saknar:
     Meta Business Suite → Skapa sida). Krävs av API:t.
  3. developers.facebook.com → My Apps → **Create App** → typ *Business*
     → namn t.ex. "Zeus lookup". Lägg inte till fler produkter än du behöver.
  4. Tools → **Graph API Explorer**: välj appen, User Token, lägg till
     behörigheterna `instagram_basic`, `pages_show_list`,
     `business_management` → Generate Access Token (logga in med ditt FB).
  5. I Explorer: kör `GET me/accounts?fields=name,instagram_business_account`
     → kopiera `instagram_business_account.id` → det är **IG_USER_ID**.
  6. Förläng token (kortlivad dör på ~1 tim): kör i Explorer
     `GET oauth/access_token?grant_type=fb_exchange_token&client_id=<APP-ID>&client_secret=<APP-HEMLIGHET>&fb_exchange_token=<TOKEN>`
     (App-ID/hemlighet under appens Settings → Basic). Svaret är en
     långlivad token (~60 dagar) → det är **IG_ACCESS_TOKEN**.
  7. Lägg båda i PC:ns `.env`, starta om workern — bannern ska visa
     `Instagram-värdering: PÅ`. Får agenten "Permission denied": växla
     appen till **Live mode** (reglaget överst i app-panelen).
  8. Var ~60:e dag: upprepa steg 6 med den gamla token och byt i `.env`
     (workern säger till när den gått ut).

- [ ] **PC: aktivera nya agentkedjan** — kör `update.bat` + starta om workern.
  (Utan detta: ingen write_file, inga skill-förslag, ingen rapportsynk.)
- [ ] **Läs första Market Scout-rapporten** (körs 07:00 dagligen) — ge Claude
  träff/miss så rubriken kalibreras.
- [ ] **Granska skill-förslag** i admin ("Skills — mastermind") när de dyker
  upp — läs HELA instruktionen innan godkännande.
- [ ] **Roblox: Nightfall Hollow** — speltesta hela bygget (natt 1→5), sedan
  publicera: File → Publish + Game Settings → Security → API Services ON +
  HTTP Requests ON. Guide: `games/shade/RELEASE.md`.

## Byggkö (Claude/Zeus bygger — säg "kör" på nästa)

1. ~~Morgonbrief 07:30~~ **KLAR** — schemalagd; första briefen körs när
   workern är online (onsdag). Prompten för-digereras ur databasen.
2. ~~Veckoretro~~ **KLAR** — söndagar 17:00; ärlig fyrsektionsretro med
   kalibrering från dina 👍/👎; förbättringar föreslås som skills.
3. ~~Kostnad per uppdrag~~ **KLAR** — tokens per körning i uppdragslistan;
   kronor visas när priser satts i .env (PRICE_SEK_PER_MTOK_IN/_OUT).
4. ~~Videovärdering i scouten~~ **KLAR** — `youtube_lookup` (sök eller
   enskild video-URL) ger visningar/ålder/kanal. Nyckeln läses ur `.env`
   på PC:n av verktyget självt och skickas aldrig till modellen, till
   loggen eller till Supabase.
5. ~~Pipeline-tavla~~ **KLAR (v1)** — Godkänn BUILD skapar kort; stegen
   godkänd → bygge → test → redo → skeppad → säljer flyttas i admin.
6. ~~Notiser~~ **KLAR (rörläggning)** — Zeus mejlar dig direkt när ett
   godkännande väntar, och levererar brief/scout/retro-resultat till din
   inkorg. Aktiveras med RESEND_API_KEY + NOTIFY_EMAIL_TO i PC:ns .env
   (resend.com, gratis).

*Onsdag: `start-worker.bat` gör numera git pull själv — ETT dubbelklick
räcker (update.bat behövs inte separat längre).*

## Optimering (tokens + fart)

- [x] **Steg 1 (riskfritt):** historik-trim i agent-loopen — äldre stegs
  långa payloads kapas till 300 tecken (senaste steget alltid fullt;
  verifieraren behåller full historik). Upp till 86 % mindre historik.
  Cache-ordningen verifierad optimal och låst med kodkommentar.
- [ ] **Steg 2:** kör ons–fre, läs kostnadsmätaren → baslinje per scout/brief.
- [x] **Steg 3 (2026-08-27, efter dyra värderingar à 23–26 kr):**
  (a) Ärlig kronor-mätare — cache-lästa tokens debiteras 0,1x och
  cache-skrivna 1,25x som hos Anthropic (gamla mätaren tog fullpris för
  allt och överdrev kostnaden); konsolen visar cache-träff % per uppdrag.
  (b) Verifieraren får kapade fält (2 000 tecken) i stället för hela
  40k-sidor — samma bevis, bråkdel av tokens. (c) Värderingsmallarna kör
  [TEXTLÄGE] (ingen skärmdump, ingen fönsterlista). (d) Modellnivåer:
  [TEXTLÄGE]-uppdrag kör claude-sonnet-5 (2/5 av priset) som standard —
  återställ med AGENT_MODEL_RESEARCH=claude-opus-5 i .env. Kvar:
  bildbantning för GUI-arbete (värderingarna behöver den inte längre).

## Kursändring 2026-08-27 — "jag får inget värde av systemet"

*Ägarens dom efter första veckorna. Diagnos: systemet producerade läsläxor
(rapporter, värderingar, frågor) i stället för utfall. Tre åtgärder byggda
samma dag:*

1. **⚡ Beslut-kortet i admin** — Beslutsacceleratorn v1, dogfoodad på
   ägaren själv (kund #1). Varje beslut loggas med klocka; "Pressa med
   Zeus" ger REKOMMENDATION / STARKASTE MOTARGUMENTET / RISK OM FEL /
   GÖR INOM 10 MINUTER; stängs som beslutat/parkerat. Kärnmåttet är
   tid-till-beslut. (Tabell: agent_decisions, migration 023.)
2. **10-sekundersregeln** — Fynd-korten visar vad + edge + ärligaste
   invändningen direkt; hela resonemanget bakom ett veck. Avgjorda och
   SKIP-fynd viks undan. "Att göra nu" visar öppna beslut först.
3. **Scouten vänd inåt** — 💢-rutan i Fynd är huvudintaget: ägaren
   kastar in EN rå irritation, Zeus gör värderingsjobbet (facit: hans
   egna observationer slår webbresearchen). Webbscouten nedskruvad till
   tis+fre 07:00, max 2 fynd per körning, hellre noll än ljummet.

4. **🔴 Live-cockpit — Zeus i realtid** (tillagt samma dag, efter ägarens
   observation att vi glidit från datorassistent-ambitionen). Mätningen gav
   honom rätt: skrivbordshandlingarna gick från 139 av 232 (60 %) veckan
   innan till 2 av 320 (0,6 %) senaste veckan — inte för att verktygen tagits
   bort (alla 25 finns kvar) utan för att allt nytt byggts som schemalagd
   `[TEXTLÄGE]`-kognition med skärmen avstängd. Cockpiten vänder det:
   kortet dyker upp av sig självt när något kör, visar steg + verktyg +
   resultat med 2 sekunders uppdatering, och har en **styrruta** — ägaren
   skriver en korrigering mitt i körningen (agent_nudges, migration 024)
   som agenten läser vid nästa steg och bär med sig resten av körningen.
   Styrning är DATA precis som målet: den kan ändra *vad* som görs, aldrig
   öppna en grind. Skärmdumpar lämnar fortfarande aldrig PC:n — skärmen
   tittar man på på datorn, cockpiten visar tanken.

5. **🖥️ Gör på datorn** (2026-09-16) — mallen som saknades: ett riktigt
   skrivbordsuppdrag utan `[TEXTLÄGE]`, så skärm, fönsterlista och händer
   är på. Den tvingar verifiering mot skärmen efter varje steg och säger åt
   agenten att beskriva vad den ser i stället för att gissa vidare när den
   fastnar — då styr du den vidare från cockpiten.
6. **Handkontroll (måndag 08:00)** (2026-09-16) — schemalagt veckoprov som
   faktiskt använder händerna: fönsterlista, run_shell, öppna Anteckningar
   och skriva + verifiera på skärmbilden (stängs utan att spara), webbläsare,
   read_file. Rapport till `docs/health/handkontroll-<datum>.md` med
   OK/TRASIGT per prov och en verdict-rad. Syftet är att upptäcka att en
   hand slutat fungera INNAN du behöver den skarpt.
7. **🏛️ Styrelsemöte** (2026-09-16) — formulärmall: affärsidé, målkund,
   problem, produkt, affärsmodell, fas, största beslutet, mål 6–12 mån och
   valfri data. Tomma fält skickas som `[ej angivet]` och behandlas som
   öppna frågor — Zeus fyller aldrig i dem. Lägen: hela mötet (analys →
   debatt → omröstning → memo), djupanalys av en enskild plats, eller bara
   debatt när analyserna redan finns. Guardrails (inget påhittat, allt
   taggat, CURRENT DATA NOT VERIFIED) följer med i ALLA lägen, liksom
   regeln att platserna är roller och aldrig riktiga personer. Långa svar
   renderas nu i läsvyn i stället för som avhuggen logg.

*Medvetet INTE gjort (föreslogs men valdes bort ur paketet): veckokontrakt
i retron och intäktsklocka — omprövas när cockpiten och beslutskortet
använts en vecka.*

## Roadmap v2 — adoptioner från Carstens PM-OS + nästa varv

*Triage gjord 2026-08-24. Redan infört: brutal review-grind (scout),
three-strike graduation (retro), skill-gallring med ålder. Principen
"äg ett ögonblick, inte en uppgift" styr admin-mallarna framåt.*

**Fas 1 — Drift & baslinje (onsdag–fredag)**
- Starta workern (ett dubbelklick) → första scout/brief/retro-varven.
- Läs kostnadsmätaren → baslinje kr per scout/brief. Fixa det som skaver
  i verklig drift. Ge 👍/👎 på fynden.
- ~~Quick win: 🧠 Beslut-mall~~ **KLAR** — i admin nu.

**Fas 2 — Token-optimering steg 3**
- ✅ **Text-läge BYGGT** — scout/brief/retro kör nu utan skärmdumpar
  ([TEXTLÄGE]-markör i schemat; rollback = ta bort markören med en
  SQL-rad). Väntat: ~70–80 % billigare + snabbare på ren kognition.
- Kvar (efter mätning): bildbantning för GUI-arbete; modellnivåer SIST
  med före/efter-siffror.

**Fas 3 — L2 MINNE** ✅ **BYGGT** (aktiveras onsdag; kalibreras i drift)
- agent_memory + remember-verktyg (mastermind-gatat) + injektion per
  uppdrag + admin-kort "Minne".
- NYTT från Carsten: "Lär Jarvis"-ruta i admin (ägaren skriver minnen
  direkt — ägaren ÄR masterminden) och färskhetsdatum på varje minne
  ([STALE]-åldring; retron omprövar gamla minnen).
- Klart när: Jarvis refererar korrekt till ett tidigare beslut oombedd.

**Fas 4 — Källregister** ✅ **BYGGT** (live i admin nu; scouten läser det
från och med nästa körning)
- agent_sources-tabell (namn, url, tier 1/2, aktiv) + admin-kort, så
  scout-källor läggs till/pausas utan att röra prompten. Tier 1 = läs
  djupt, tier 2 = skumma.

**Fas 5 — Knowledge-lint + modellnivåer**
- ✅ **Knowledge-lint BYGGT** — körs den 1:a varje månad 16:00: granskar
  hela kunskapsbasen (motsägelser, [STALE], föräldralöst, luckor) och
  levererar en prioriterad åtgärdslista. Schemaläggaren fick månadsstöd.
- Kvar: modellnivåer, utvärderas med mätardata.

**Avstått, medvetet:** AI-röst/bias-hooks (finlir för textproduktion,
inte vår flaskhals) · Whisper-transkript · multi-sessions-kö (N=1) ·
Obsidian (admin-rapporterna täcker det) · jobb-varianten för Customer
Care (byggs i JOBB-Claude med företagets connectors — aldrig i Zeus,
per chartern om kunddata).

## Parkerat (medvetet)

- AI growth system som tjänst — villkorad BUILD; aktiveras efter 2 veckors
  stabil egen drift av scout-loopen (se docs/scouting/varderat-ai-growth-system.md).
- Material/scavenging-ekonomi i Nightfall Hollow; fler rum/våningar.
- Zeus som säljbar produkt — Zeus är fabriken, inte varan (se ROADMAP-doktrin).
