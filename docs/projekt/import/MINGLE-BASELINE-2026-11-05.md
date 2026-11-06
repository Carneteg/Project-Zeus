### ⚡ Zeus Project Baseline Report

* **Projektets namn:** Mingle (Carneteg/Mingle, privat repo, `main`; senaste commit 43a8a4a 2026-11-02, #407; klonen är shallow).
* **Primärt syfte:** En gratis social mötesapp där man lär känna människor i levande rum kring intressen, för vänskap, dejting eller båda, innan bilder, svep och betalväggar tar över (README.md:3-5, 21). Framgång mäts i trygga, ömsesidiga relationer och verkliga möten, inte i skärmtid (README.md:45, 179).
* **Teknisk stack:** Expo 57 / React Native 0.86 / React 19 / TypeScript 6 / React Navigation 7 (package.json; README.md:209-213). Supabase i form av Auth, Postgres+RLS, Storage, Realtime/Presence, 13 Edge Functions och 175 migrationer (`supabase/functions/`, `supabase/migrations/`). LiveKit för röst (package.json, `supabase/functions/livekit-voice`). Netlify för webb och portal (README.md:223), EAS-profiler i eas.json, Resend för SMTP, Google Cloud Vision för bildkontroll, Turnstile för CAPTCHA och Scaleway för backup (docs/PILOT_TODO.md:8-19, 63-64, 87-88). Inget LLM-beroende i `src/` eller i funktionerna.
* **Nuvarande status:** Uppskattning: koden för piloten är cirka 85–90 % klar och pilotberedskapen totalt cirka 55–60 %. Produktkoden för Stockholm-MVP:n är byggd (README.md:185-187; docs/IMPLEMENTATION_STATUS.md:52). I PILOT_TODO är 30 rutor bockade och 48 öppna (docs/PILOT_TODO.md). Det mesta som saknas är externt:
  - inga signerade iOS- eller Android-byggen (docs/IMPLEMENTATION_STATUS.md:46; docs/PILOT_TODO.md:93-97),
  - inga namngivna moderatorer, och minsta privilegium är otestat (docs/PILOT_TODO.md:28-34),
  - juridisk operatör, org.nr och DPIA/RoPA saknar ägare och signatur (docs/PILOT_TODO.md:39-47, 80-86; docs/compliance/records-of-processing.md:12-16),
  - personuppgiftsbiträdesavtal med Supabase saknas (docs/PILOT_TODO.md:51),
  - 18+-grinden är avstängd (docs/PILOT_TODO.md:86),
  - VoiceOver/TalkBack, butiksformulär och ett signerat GO_NO_GO återstår (docs/GO_NO_GO.md:9-20 är tomma).
  - Verklig användardata: 8 profiler och 3 verifierade per 2026-10-02 (docs/01_STRATEGY/2026-10-02-research-profilbild-dold-eller-obligatorisk.md:14).
* **Identifierade risker/brister:**
  - **Säkerhet:** Lagringspolicyn för `voice` tillåter läsning för alla inloggade (`supabase/migrations/20260801075130_make_legacy_buckets_private.sql:9-11`). Ingen senare migration skärper den. Om den rättats direkt i databasen är obelagt.
  - **Schemadrift:** Flera ändringar gjordes direkt mot den enda hostade miljön och bokfördes i efterhand. CI måste sed-patcha migrationer för att en ren replay ska gå igenom (.github/workflows/ci.yml:118-140; CLAUDE.md:68). Det finns ingen staging.
  - **Föråldrade dokument:** AUDIT.md (2026-08-01) säger NO-GO och att en kill switch saknas (AUDIT.md:20, SAFE-07). Kill switchen finns sedan dess (`supabase/migrations/20260802120745_add_pilot_kill_switch.sql`). docs/PRODUCT_ROADMAP.md:5,15 beskriver fortfarande avatarvärld och "Mingel". docs/GO_NO_GO.md:72 säger elva rum, medan README.md:78 säger tre pilotrum. Agenter riskerar att agera på inaktuella källor.
  - **Licens:** LICENSE är MIT med "Copyright (c) 2015-present 650 Industries, Inc. (aka Expo)" (LICENSE:1-3). Det är en mallrest i ett privat produktrepo. Rätt rättighetsinnehavare saknas.
  - **Hemligheter:** Inga hittades. Bara anon-nyckeln exponeras, och `.env` ignoreras (.gitignore; .env.example:3-5). Projektets ref finns i klartext, men den är publik.
  - **Tester:** Det finns 236 jest-fall i 52 filer under `src/lib/__tests__`. `supabase/tests/contracts.sql` har 4583 rader och körs mot en ren databas i CI (ci.yml:147-153). Lint, typecheck, e2e-webb och Expo Doctor körs också. Skärmkomponenterna har inga enhetstester (obelagt om de täcks av e2e).
  - **GDPR och verkliga användare:** Appen behandlar känsliga uppgifter: dejtingintention, känsliga profilval med samtycke (README.md:155), bilder och plats. Ändå är DPIA:n oskriven och controller-fälten är platshållare (records-of-processing.md:12-16). Om förhandssamråd med IMY behövs är obeslutat (docs/PILOT_TODO.md:83). Utan backup med point-in-time recovery kan upp till ett dygns data gå förlorad (docs/PILOT_TODO.md:62).
  - **Butiker:** Knappen "Köp mig en kaffe" i appen riskerar avslag enligt Apples regel 3.1.1 (docs/STORE_REVIEW.md:116-118). Bundle-id `com.mingle.app` (app.json:64,77) är inte verifierat som ledigt (obelagt).
  - **Personberoende:** Grundaren äger alla externa steg (docs/PILOT_TODO.md:121-151). Agenter har stående rätt att merga ändringar i auth och personuppgifter (AGENTS.md:32-35), vilket gör PR-flaggningen till enda kontrollen.
* **Affärsmodell och målbild (förslag):**
  - **Vem betalar:** Medlemmen betalar aldrig. Grundarbeslut 16: "Gratis, donationer är det enda. Inget byggs." (docs/DECISIONS/2026-10-03-beslutsrundan.md:25). Det finns ingen premiumnivå och ingen köpt synlighet (docs/09_FUNDING/Mingle_executive_summary_2026-10-01.pptx, slide 1; docs/GO_NO_GO.md:73). Intäkterna kommer från donationer via Patreon och Buy Me a Coffee på sajten (docs/DECISIONS/2026-10-02-sajten-fas-7.md:10). En hypotes som ännu inte prövats är avgifter på betalda event via värdar, alltså B1, med fem värdsamtal som test (docs/DECISIONS/2026-09-29-panelfynd-ar-hypoteser.md:33-35). Förslag: kostnaderna täcks av donationer och eventuellt bidrag eller stöd för social sammanhållning. Ingen finansieringskälla för bidrag finns i repot (obelagt).
  - **3 mån:** Signerade byggen, GO, och piloten öppnad för de första 30 medlemmarna i Stockholm (docs/PILOT_TODO.md:139). Pilotpulsen mäter North Star (RMSC v1) och "träffar på riktigt per 100 aktiverade" (docs/PILOT_TODO.md:148-151).
  - **12 mån:** Bevisad tratt från rum till verklig träff, publik lansering i Sverige och driftskostnader som täcks av donationer. Siffror är obelagda.
  - **Målkund:** Vuxna 30–60 år i Stockholm som är trötta på svepappar (README.md:51-58).
  - **Får aldrig hända:** Betalvägg eller köpt synlighet (README.md:170). Exakt plats före samtycke (README.md:175). En minderårig i appen. En läcka av bilder eller avsikt.
  - **Karaktär:** Trygg, långsam, samtyckesdriven, svenskspråkig och mätt på möten, inte på skärmtid.
* **Gap nuläge → målbild:**
  1. Juridisk operatör, PUB-avtal, DPIA och RoPA signeras. *Låser upp: laglig pilot med verkliga användare (validering).*
  2. EAS-signering och fysiska byggen, med P0-, tillgänglighets- och säkerhetsmatrisen körd. *Låser upp: GO-beslut och TestFlight/closed testing (validering).*
  3. Två moderatorer och två 18+-granskare bemannas, och 18+-grinden slås på. *Låser upp: säker pilotöppning (validering).*
  4. De första 30 medlemmarna och mätning via Pilotpulsen. *Låser upp: första evidensen för North Star (validering → donationsunderlag).*
  5. Donationsknappen i appen hanteras enligt Apples regel 3.1.1 och kopplas till en tydlig "Stöd Mingle"-sida. *Låser upp: donationsintäkt utan butiksavslag (intäkt).*
* **Zeus Action Plan (Next Steps):**
  1. **Grundarpaketet, juridik och konton:** operatörsuppgifter, PUB-avtal med Supabase, DPIA-signatur, samt Apple- och Google-konton (docs/PILOT_TODO.md:39-51, 93-94). Zeus följer detta som en blockerlista. Utan det rör sig inget annat.
  2. **Signerade kandidatbyggen och säkerhetsgrinden** på en exakt commit (`preview`-profilen i eas.json; docs/PILOT_TODO.md:95-118). Därefter fylls docs/GO_NO_GO.md i.
  3. **Säkerhetsfix och städning av sanningskällor:** skärp läsningen av `voice` (migration 20260801075130:9-11). Märk AUDIT.md och PRODUCT_ROADMAP.md som historik. Rätta LICENSE. Vidare en staging- eller branch-databas för att stoppa schemadriften (ci.yml:118-140).
  4. **Bemanning:** två moderatorer och två 18+-granskare, med test av minsta privilegium (docs/PILOT_TODO.md:28-34).
  5. **Zeus-koppling:** Zeus läser bara aggregerade data från Pilotpulsen (`staff_structure_metrics`, migrationerna `20261102180557_structure_metrics.sql` och `20261002150000_north_star_metrics.sql`) som KPI-flöde till kontrollplanet. Zeus rör aldrig medlemsrader (AGENTS.md:28-31). Repot har ingen koppling till Zeus eller till Polymorphic AI Engine (sökning gav 0 träffar), och Mingle använder ingen LLM. Någon roll för Polymorphic finns därför inte i dag (obelagt).
