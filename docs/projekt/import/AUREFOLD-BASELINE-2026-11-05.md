### ⚡ Zeus Project Baseline Report

* **Projektets namn:** Aurefold (Carneteg/Aurefold). Shallow-klon. Senaste commit 5c20dd9 2026-09-27. Enda grenen och standardgrenen är `claude/interactive-house-map-rzboaq` (.github/workflows/keepalive.yml:11-13). *Kanon och manus tillhör författaren. Zeus analyserar bara sajten, verktygen och affärssidan.*
* **Primärt syfte:** En författarplattform för den episka fantasyserien Aurefold (bok ett: *The Bell of Silence*). Sajten aurefold.com bygger en deltagande läsargemenskap (House Test, Ledger Question, The Moot) som ska leda läsare till Patreon och en tryckt utgåva (CNAME; strategy/community/Aurefold_Community_Fandom_Patreon_Strategy_v1.0.md:7-17).
* **Teknisk stack:**
  - Statisk HTML/CSS/JS utan byggsteg, publicerad via GitHub Pages (README.md:3-6; .github/workflows/pages.yml:29-38).
  - Supabase-projektet `aurefold-site` (eu-north-1, gratisnivå) för röster, läsarkonton via magisk e-postlänk, recensioner och community-mätning (data/community.js:5-20; README.md:126-128).
  - 61 migrationer under `supabase/migrations/`. De bygger också ett författarverktyg: kanondatabas, manussynk, kunskapsgraf, tidslinje, objektkontinuitet och en release-grind, med UI i `admin/*.html` (MATERIAL_CONTINUITY.md; SECURITY_HARDENING.md).
  - Python-tester under `tests/` och en MediaWiki under `wiki/`.
  - Tredjepartstjänster: GA4 med samtycke, MailerLite och Patreon (privacy.html:98, 146-150).
* **Nuvarande status:** Uppskattning: sajten och verktygen är cirka 75 % klara, affärsmotorn cirka 25 %.
  - Bok ett är ute som gratis e-bok på Kindle samt som PDF och EPUB. Den har inte korrekturlästs professionellt. Den tryckta utgåvan väntar på en crowdfunding (book.html:113, 127-140, 189-193).
  - Patreon är länkat (data/community.js:142), men repot saknar verifierad koppling till medlemskap. `patreon_intent` är bara ett klick (strategy/community/COMMUNITY_GROWTH_IMPLEMENTATION_STATUS.md:145).
  - Hela tratten från House Test till Patreon är inte verifierad live (samma fil, :181).
  - Omslaget har en interimistisk, rasterredigerad titel. Baksidestexten bryter mot kanon och är inte publicerad (README.md:107-115).
  - Medlemsantalet visas inte förrän det når cirka 30–50 (data/community.js:57-67). Faktiska siffror är obelagda.
* **Identifierade risker/brister:**
  - **Föråldrade dokument (för agenter):** Statusfilen v27 som rutinen pekar på är ersatt (README.md:25-30). Den anger 27 kapitel och slutraden "She kept walking" (Aurefold_STATUS_NEXT_STEPS_v27_0.md:19-21, 108-111). Gällande master har 47 kapitel och ett interludium och slutar med "She went east." (claude-handoff/ACTIVE_STATE_2026-08-17.md:28, 44; CLAUDE.md:62). README.md:20-22 säger Constitution v1.8, Locks #001–#084, prologue och 34 kapitel. CLAUDE.md:23-26, 51 säger v1.9 och #085. Det finns över 20 ersatta filer i roten.
  - **Infrastruktur:** Gratisnivån pausar projektet efter sju dagar. Det hålls vid liv av ett dagligt cron-anrop (keepalive.yml:3-6, 17). Kanondatabasen med manusets sektionstexter (ACTIVE_STATE:27) ligger på gratisnivån. Backup och återställning är obelagda i repot.
  - **Standardgren:** Deploy och cron körs från en `claude/*`-gren (pages.yml:4-5). Det finns inget skydd för `main` (obelagt).
  - **Licens och IP:** LICENSE saknas. Ingen upphovsrättsrad finns för sajtens kod eller för text och bild. Om repot är publikt eller privat är obelagt, eftersom GitHub-API:t inte var tillgängligt.
  - **AI-genererat innehåll:** 78 AI-bilder, där vattenmärket `AI生成` beskurits bort på grundarens order, ligger i en publik bucket (ACTIVE_STATE:80-85). AI-översatta utgåvor ges ut utan mänsklig granskning (CLAUDE.md:73-78). Detta är en risk för transparens enligt EU:s AI-förordning artikel 50 och för plattformarnas villkor, till exempel KDP:s krav på att deklarera AI-innehåll. Den juridiska bedömningen är obelagd.
  - **Hemligheter:** Inga hittades. Bara anon-JWT:n finns (`role: anon`, data/community.js:13; keepalive.yml:8-9).
  - **Säkerhet:** RLS och invoker-härdning är dokumenterade (SECURITY_HARDENING.md:5-31). `admin/` publiceras inte till Pages, eftersom bara `./*.html` kopieras (pages.yml:31-33).
  - **Tester:** De fyra testerna i CI (manuscript-sync-tests.yml:94-100) läser migrations-SQL som text. De kör inte mot någon databas (tests/test_security_hardening.py:6-12). Sajtens JavaScript har inga tester, och ingen e2e-kontroll av Moot- eller House-flödet finns.
  - **GDPR:** Läsarkonton (e-post), publika recensioner med namn, webbläsar-ID och community-milstolpar behandlas (privacy.html:118-150). Personuppgiftsansvarig och organisationsnummer saknas på sidan, och lagringstider anges inte. Bara info@aurefold.com finns (privacy.html:157-159).
* **Affärsmodell och målbild (förslag):**
  - **Vem betalar:** Läsare som betalar för närhet och process på Patreon, med nivåer på cirka 4, 8 och 15 euro: kommenterade kapitel, Q&A och processmaterial (Patreon-strategin:94-110; publishing/Patreon_Page_Master_v1.0.md:70, 410-412 säger att gällande priser behålls). Dessutom crowdfunding för tryckt utgåva och samlarutgåva (book.html:129, 189-193; Patreon_Page_Master:152). Boken själv är gratis. Bidrag från Kulturrådet eller Författarfonden finns inte i repot (obelagt).
  - **3 mån:** Tratten verifierad live. Första verifierade Patreon-medlemmar, gratis och betalande. Regelbunden kadens för Ledger Question (COMMUNITY_GROWTH…:181-186). Mått: andelen som återvänder och deltar igen (Patreon-strategin:188).
  - **12 mån:** Korrläst bok ett, slutligt omslag och genomförd crowdfunding för tryck. Mätbara intäkter från Patreon. Belopp är obelagda.
  - **Målkund:** Vuxna läsare av politisk och litterär episk fantasy på engelska, med översättningar som sekundärt spår (book.html:122; Patreon_Page_Master:15-18).
  - **Får aldrig hända:** Betalning eller röster köper eller avgör kanon, mysterier eller karaktärsöden (Patreon-strategin:107, 190-198; CLAUDE.md:122). Zeus eller AI ändrar manus eller kanon (CLAUDE.md:75). Klick räknas som medlemskap eller intäkt (COMMUNITY_GROWTH…:172).
  - **Karaktär:** Arkivets röst. Mysteriet skyddas och ingen House har rätt. Communityn byggs före kampanjen.
* **Gap nuläge → målbild:**
  1. Live-verifiering av House Test → Moot → Banner → Patreon-intent, plus en verklig koppling till Patreon-medlemskap. *Låser upp: första mätbara konvertering (intäkt/validering).*
  2. Professionell korrektur och slutligt omslag inklusive baksidestext. *Låser upp: tryckfärdig produkt och förutsättning för crowdfunding (intäkt).*
  3. Juridisk städning: LICENSE och upphovsrätt, AI-märkning av bilder och översättningar, samt ansvarig och lagringstider i integritetspolicyn. *Låser upp: tål granskning från KDP, Kickstarter och Patreon (riskreduktion).*
  4. Uppgradering från Supabase-gratisnivån eller dokumenterad backup. *Låser upp: driftsäker community och kanondatabas (validering).*
  5. Crowdfunding-kampanj. *Låser upp: tryckintäkt (intäkt).*
* **Zeus Action Plan (Next Steps):**
  1. **Verifiera och mät tratten** i en read-only-körning av COMMUNITY_GROWTH…:181. Zeus läser bara aggregat från community-dashboarden (`supabase/migrations/20260819055500_community_manager_dashboard_v1.sql`) och `author_security_posture` (SECURITY_HARDENING.md:18-31) som KPI- och hälsoflöde. Zeus skriver aldrig till kanon- eller manustabeller.
  2. **Riv dokumentdriften utanför kanon:** README:s versionstabell ska peka på `canon/SOURCE_REGISTRY.md`. Ersatta rotfiler flyttas till ett arkiv, i samråd med författaren eftersom de rör kanon-provenans. Standardgrenen döps om till `main`.
  3. **Juridiskt paket:** LICENSE och upphovsrätt, en AI-transparensrad för bilder och översättningar, samt komplettering av privacy.html med ansvarig och lagringstider.
  4. **Driftsäkring:** Supabase Pro eller schemalagd export och backup i stället för keepalive. Lägg till en e2e-röktest av Moot och House Test i CI.
  5. **Polymorphic AI Engine:** Repot nämner varken Zeus eller Polymorphic (sökning gav 0 träffar). En naturlig roll, som är ett förslag och obelagd, är att generera material utanför kanon: sociala format (marketing/social/*, AUREFOLD_Google_Flow_Trailer_Prompts.md) och översättningar enligt CLAUDE.md:73-78. Allt utdata ska märkas NON-CANON eller AI-översättning, och författaren godkänner det före publicering.
