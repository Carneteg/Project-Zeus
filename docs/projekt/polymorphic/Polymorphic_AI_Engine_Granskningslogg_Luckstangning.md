# Polymorphic AI Engine — granskningslogg för luckstängning

**Datum:** 2026-11-19  
**Omfattning:** tre nya rundor om teknisk produktionsmognad, plattformsaffär, kundvalidering, ekonomi och investeringsbevis. Inga tester eller kundaktiviteter har utförts.

## 1. Agentkontinuitet och verklig exekvering

De fyra ursprungliga agentkontexterna från den första granskningen var avslutade och kunde inte återanvändas. Fyra **nya verkliga subagentkontexter** skapades med samma roller. Inga gamla körningar har simulerats.

| Agent | Roll | Ny exekveringsidentifierare |
|---|---|---|
| A | Språksemantik, exekvering och konformans | `1a1f048a-6ff2-8fae-8000-0f2ea75c681d` |
| B | Systemarkitektur, integration och plattformsgränser | `1a1f048a-7182-8e3a-8000-0f2ed3968688` |
| C | Data, samtidighet, säkerhet, drift och kostnad | `1a1f048a-7292-8393-8000-0f2e14e8be69` |
| D | Testbarhet, investerardemo, GTM och kommersiella bevis | `1a1f048a-73b2-8795-8000-0f2e7726005b` |

Samtliga läste självständigt samma fyra underlag: MD, TK, SPEC och det färdiga masterdokumentet. Den gamla granskningsloggen delades inte. Inga aktuella agentanalyser eller leads pågående syntes delades mellan agenterna.

| Runda | Genomförande | Leadkritik | Slut |
|---|---|---|---|
| 1 | Fyra oberoende rapporter, totalt 44 fynd | Individuell kritik per fynd efter att alla svar inkommit | Revidering beställd |
| 2 | Fyra omarbetningar med gränsfall och MUST/SHOULD/LATER | Ny individuell slutkritik efter alla svar | Oberoende slutprövning beställd |
| 3 | Fyra slutbedömningar med bevispaket, blockerare och betyg | Lead syntetiserar utan att dela syntesen tillbaka | Avslutade och terminerade |

Isolationen gällde agentkontext och meddelanden. Samma källfiler och samma gemensamma uppdrag var avsiktligt delade.

## 2. Leads sammanfattande kritik mellan rundorna

### Efter runda 1

- **A:** Generell patchinvers och kommutation var ogiltiga; replay-envelope ofullständig; SAFE-migrationer inte reversibla; materialiserade rollups omotiverade; TTV blandade teknisk aktivering och affärsvärde.
- **B:** Kontraktsfrysning motsade egen varning; deklarativ mapping räckte inte; full cell-/enterprise-arkitektur var för tidig; oberoende CLI och naiv baseline var inte moat; en kodbas var fel huvudkrav.
- **C:** Tenantnyckel löste inte personradering; per-tenant-metrik bröt kardinalitetsskydd; juridiska påståenden behövde primärkälla/review-gate; SOC 2/SSO/SLO fick inte byggas på antagna kundkrav.
- **D:** För bred ICP och för hårt integrationslöfte; en betalning/LOI räckte inte för hög kommersiell mognad; sekundära ARR-/multipelpåståenden ströks; retention och urvalsbias behövde bättre definitioner.

### Efter runda 2

- **A:** Providerspecifika schemagränser fick inte forma DSL; correction var inte obligatorisk aktivering; Currency och versionsfönster var ägarbeslut.
- **B:** Host-medierad egress/secretRef behövdes; engineering evidence fick inte kallas moat; integration var inte universell pilotgrind; viktade KPI:er och fasta trösklar togs bort.
- **C:** Dubbla marginalspår krävdes för att inte dölja konsultarbete; pilot behövde skriftliga ramar men inte upptids-SLA; per-tenant-DEK gjordes risk-/kunddriven.
- **D:** Fyra värdesteg separerades; holdout var kvalitet men inte moat; begränsad discovery falsifierade en wedge, inte hela företaget; pris-/paketeringsexperiment lades till.

## 3. Fyndlogg Agent A

Status **spec-stängd** avser metod/artefakt på pappret. **Empirisk** kräver verklig körning eller kunddata.

| ID | Källhänvisning och lucka | Leads huvudkritik | Agentens slutändring | Slutstatus |
|---|---|---|---|---|
| A2-01 | MD r.21–27; TK r.42–44; MDOC AT-01: same-binary obevisat | Fixtures bevisar inte alla domäner; mät människo-/LLM-insats; skilj gap/förbättring | Artefakt-hash, forbidden-diff, täckningsrapport, blockerande gap separat | **Spec-stängd; empiriskt öppen** |
| A2-02 | MDOC §5–§7, AT-01–36: ingen maskinell konformans | Allmän invers/kommutation ogiltig | T1 idempotens, snäv T2 ADD_ONLY, T3 endast testexperiment | **Spec-stängd; korpus saknas** |
| A2-03 | MD r.212; TK r.46–48; MDOC §7: determinism/replay | Envelope behövde data/policy/registry; externa effekter får ej replayas | Komplett envelope, egress av, hashmismatch-fel; Currency öppet | **Spec-stängd; empiriskt öppen** |
| A2-04 | MD r.50–51, r.213; TK r.136–148: typmigration | Text→RichText/Enum→Text inte generellt reversibla | Riktad LOSSLESS_ONEWAY/TRANSFORM/FORBIDDEN-matris | **Spec-stängd; test krävs** |
| A2-05 | MD r.161, r.177: KPI/chart utan aggregat | Rollupval omotiverat; query ≠ render | Kontrakt först, ST-09 väljer strategi; separata klockor | **Delvis spec-stängd; strategi empirisk** |
| A2-06 | MD r.153–157; TK r.58–60: fria atomactions | Mockkontrakt inte produktionsbevis | ABI + nivå 0–3 för manifest/mock/sandbox/produktion | **Spec-stängd; bygge krävs** |
| A2-07 | TK r.13–18; MDOC §12: LLM-kvalitet/modellbyte | Primärkälla och funktionell eval; providergränser ej DSL | Beteendeprober + rubric; refusal/incomplete; provideradapter | **Spec-stängd; eval saknas** |
| A2-08 | MDOC §7.3, §12: kvot/kostnad | Separera ledger från metrik; mänskligt arbete får inte döljas | Kostnadsledger, låg-kardinal telemetri, separat arbetstimme | **Spec-stängd; ekonomi empirisk** |
| A2-09 | Leadgap TTV/implementationstid; MDOC §12.4 | Seed/action inte värde; correction ej obligatorisk | G teknisk, B builder, E slutanvändare; V i syntesen | **Spec-stängd; pilot krävs** |
| A2-10 | MDOC §5.3, §6.1, §8.4: kanonisk hash saknas | Exakt scope, NaN/Infinity och policyåterkallelse | JCS/RFC 8785, hash-scope och policyomprövning | **Spec-stängd; tvärplattformstest krävs** |
| A2-11 | MDOC §11.4: multiversion/deprecation | Fasta fönster/maxversioner inte tekniska sanningar | Maskinellt policykrav; parametrar ägarbeslut | **Policyägare öppen** |

## 4. Fyndlogg Agent B

| ID | Källhänvisning och lucka | Leads huvudkritik | Agentens slutändring | Slutstatus |
|---|---|---|---|---|
| B2-01 | MD r.60–190; MDOC §8: extern plattformsgräns | Frysning motsade domäninlärning | Draft/candidate/stable och oberoende konsument-CLI | **Spec-stängd; CLI saknas** |
| B2-02 | MD r.183–190; TK r.99–111: integrationspaket | Deklarativt räcker ej; nätverk/secrets behövs | Isolerad paketkod, host-egress, secretRef och schemavariationstest | **Spec-stängd; återanvändning empirisk** |
| B2-03 | TK r.31–37; MDOC AT: konformanskit | Två implementationer ej MVP; moat/publik svit skiljs | PCS-Public + proprietär adversariell + red-test | **Spec-stängd; svit saknas** |
| B2-04 | MD r.60; MDOC §11.2/11.4: livscykel | Releasecykler tvetydiga; parametrar ägare | Upcaster, handshake och kalenderpolicy vars värden ratificeras | **Spec-stängd; ägarbeslut/test** |
| B2-05 | MD r.36–38, r.64: domänpaket/TTV | Två blueprints för tidigt; Booking inte validerad | En wedge efter discovery + en kontrasterande fixture | **Wedge empirisk; fixture spec-stängd** |
| B2-06 | MD r.221: påstådd moat | CLI/naiv baseline/formathemlighet inte moat | Engineering evidence skilt från adoption, återanvändning och kundvärde | **Moat empiriskt öppen** |
| B2-07 | Leadgap unit economics; MDOC §12 | Människor/intäkt saknades; finetune inte default | Kostnad+timmar+intäkt; routing/caching före A/B-finetune | **Spec-stängd; ekonomi empirisk** |
| B2-08 | MD r.64; TK r.58–60: specialkodsflykt | Extern process kan vara konsult | Nivå 3 engångsflagga, timmar, reuse-krav och ägarpolicy | **Process-stängd; styrning empirisk** |
| B2-09 | SPEC r.104–111; MDOC §4: produktionsskala | Cellar/enterprise för tidigt; gateway laststyrd | Serverauktorisation MUST; övrigt pilot/produktion/enterprise | **Spec-stängd; kapacitet empirisk** |
| B2-10 | Leadgap plattforms-KPI | Vikter och >90 % Goodhart-risk | Per-klass-rapportering utan vikter och stickprov | **Spec-stängd; baslinje saknas** |
| B2-11 | TK r.31–37: demo→produktionsgrind | En kodbas inte huvudkrav; integration ej universell | Delade kontrakt/PCS/artefakter; demo-shell utan affärslogik tillåten | **Spec-stängd; releasebevis saknas** |

## 5. Fyndlogg Agent C

| ID | Källhänvisning och lucka | Leads huvudkritik | Agentens slutändring | Slutstatus |
|---|---|---|---|---|
| C2-01 | MDOC §6/§10: tenantisering ej bevisad | DEK inte personradering; fuzz inte omöjlighetsbevis | Attackklasser och bevisstege; DEK riskdriven; offboarding-radering MUST | **Spec-stängd; säkerhetstest krävs** |
| C2-02 | Leadgap kostnad; MDOC §12: ingen COGS | Tenantmetrik kardinalitet; dold konsultekonomi | Separat ledger + teknisk COGS och contribution margin | **Spec-stängd; verklig ekonomi öppen** |
| C2-03 | MDOC §9.2, §7.3, §11.1: noisy neighbor | Inga kvotvärden före mätning | Mätpunkter först, kalibrerade kvoter sedan | **Spec-stängd; kapacitet empirisk** |
| C2-04 | MDOC §12.3/§15: SLO/support saknas | Pilot inte ”inga ramar”; SLA inte före drift | Pilotramar, uppmätta övningsvärden, enterprise-SLA senare | **Spec-stängd; drift saknas** |
| C2-05 | MDOC immutable revision/event/audit: radering | Tenantnyckel inte art. 17; backup/export komplexitet | Alternativmatris A–D, tombstone/backupåldring, juristgate | **Teknik delvis spec-stängd; juridik öppen** |
| C2-06 | Källorna saknar AI-regelpolicy | Exakta datum/roller kräver primärkälla/jurist | Primärkällnyans och juridiskt review-gate; UI-märkning ≠ compliance | **Juridiskt/ägaröppet** |
| C2-07 | MDOC Bearer/authz: trustbevis/enterprise | SOC 2/SSO inte universellt tidigt | Hotmodell/SBOM/VDP, kunddriven trust-roadmap | **Spec-stängd; externa bevis saknas** |
| C2-08 | MD r.211; TK r.82–111: demo blast radius | Feature-gate vs separat artefakt ej förutfattat | Hotmodellsval och test mot faktisk produktionsmiljö | **Spec-stängd; releasebevis krävs** |
| C2-09 | MD r.195–202; SPEC r.104–111: kapacitet | Alternativmotorövning för dyr tidigt | Kapacitetssvep + export/kontraktstest; motorbyte vid krav | **Spec-stängd; mätning saknas** |
| C2-10 | TK r.13–19: LLM-dataresidens | Avtal och providerförmåga inte tekniskt antagande | DPA/subprocessorbevis + promptdataklassificering | **Avtal öppna; gatewaytest saknas** |
| C2-11 | TK r.58–60: connector-konsultrisk | Fasta reuse/tjänstetal och monoton trend fel | Stratifierad mätning och återanvändningsandel per tillfälle | **Process-stängd; kundtrend saknas** |
| C2-12 | Leadgap onboarding/TTV | Seed/action inte realiserad nytta | TTFV/produktion/kundvärde separerade | **Spec-stängd; pilotdata saknas** |

## 6. Fyndlogg Agent D

| ID | Källhänvisning och lucka | Leads huvudkritik | Agentens slutändring | Slutstatus |
|---|---|---|---|---|
| D2-01 | Källorna saknar ICP | För bred ICP; Booking+betalning ej bevisat löfte | Discovery-scorecard och ett beachhead-case efter urval | **Process-stängd; ICP empirisk** |
| D2-02 | Källorna saknar distribution | Byrå kan vara kund+kanal; kostnad/möte otillräckligt | Kanalvillkor, konvertering, retention och gap-rate | **Process-stängd; kanal empirisk** |
| D2-03 | Leadgap värde/retention | TTFV och W4/W8 otillräckliga | G/B/E/V samt slutanvändare, kadens och senare NRR | **Spec-stängd; kunddata saknas** |
| D2-04 | TK:s sex demotricks: affärskoppling | Scorecard inte externt affärsbevis | Behålls endast internt QA med evidenslänk | **Internt process-stängd** |
| D2-05 | MD r.219–221: token/moat/säkerhet | Sekundära ARR/multiplar ströks; E1 behövde korrekthetskostnad | Samma orakel, total kostnad per korrekt ändring; påståendespärr | **Protokoll stängt; resultat saknas** |
| D2-06 | Leadgap konsultfälle | Timmar inte monotona; specialarbete kan gömmas | Normaliserade timmar, no-bespoke även blueprint/connector | **Process-stängd; trend empirisk** |
| D2-07 | Leadgap växande moat | Ingen tyst cross-tenant-träning; storlek vanity | Opt-in/ägarskap; frozen holdout + adoption/värde krävs | **Policy spec-stängd; moat empiriskt öppen** |
| D2-08 | Källorna saknar unit economics | Symbolisk betalning svag; loaded cost ej cirkulär | Contribution margin med faktisk loaded cost; CAC separat | **Spec-stängd; ekonomi empirisk** |
| D2-09 | TK r.99–111: Auto-Mocker-backfire | Riktig betalning inte universellt seedkrav | Icke-simulerad väg endast för motsvarande påstående/behov | **Spec-stängd; integrationsbevis vid behov** |
| D2-10 | MDOC r.5, AT-22–35: tredjepartssäkerhet | Pentest nödvändigt men ej full enterprise | Kompletterande AT + pentest + avtal/drift | **Spec-stängd; externa bevis saknas** |

## 7. Konsoliderade beslutsgates och slutblockerare

| Gate | Huvudsyfte | Blockeras av |
|---|---|---|
| G0 | Ägarbeslut, mätdefinitioner och discovery | Obesluten kanonisk modell, wedgeprocess, finans- och juridikpolicy |
| G1 | Minimal exekverbar teknisk kärna | Ingen implementation/avsedd stack, PCS och replay saknas |
| G2 | Dogfood, portabilitet och kostnadsbaseline | Same-binary, oberoende CLI och ledger inte körda |
| G3 | Verkliga partners, aktivering och betalning | Rekrytering, datatillgång och okänd betalningsvilja |
| G4 | Produktionshärdning | Pentest, avtal, kapacitet, incident- och restorebevis saknas |
| G5 | Repeterbarhet och seed | För få kunder/kohortdata, distribution och retention obevisade |

De viktigaste kvarstående riskerna är inte längre oklar syntax utan:

1. Ägare fattar inte nödvändiga beslut.
2. PCS/same-binary avslöjar att runtimen är för smal.
3. Verkliga ändringar kräver dold specialutveckling.
4. AI-kostnad och mänsklig support gör marginalen svag.
5. Kunder uppskattar demon men betalar inte.
6. Användning och retention inte överlever initial byggfas.
7. Säkerhets-/juridikkrav fördröjer persondata och produktionssättning.
8. Återanvändning och korpus förbättrar inte kundvärde tillräckligt för moat.

## 8. Leads slutliga syntesavvägningar

1. **Nu-betygen hölls i huvudsak fast.** Tre rundor utan implementation får inte höja produktions- eller affärsbetyg.
2. **Minimalt plattformsbygge före bredd.** En wedge-fixture och en kontrasterande portabilitetsfixture prioriteras före fem domäner, partnerkatalog och multicell.
3. **Ingen universell integrationsgrind.** En riktig integration krävs när kundbehov eller integrationspåstående kräver den.
4. **Contribution margin är konsultdetektorn.** Enbart teknisk COGS kan dölja onboarding och support.
5. **G/B/E/V används i stället för en sammanslagen TTV.** Detta förhindrar att demoaktivering förväxlas med realiserad affärsnytta.
6. **Moat-påståenden spärras.** PCS, CLI och naiv baseline är engineering evidence, inte försvar i sig.
7. **Juridik är review-gate.** Tekniska kontroller ger inte automatiskt GDPR- eller AI Act-efterlevnad.
8. **Unicorn-luckan kan inte dokumenteras bort.** Den kräver uppmätt problemomfattning, distribution, retention, ekonomi och försvar över tid.
9. **Ingen fjärde runda behövdes.** Samtliga 44 fynd hade slutstatus; restskillnaderna är redovisade som ägarbeslut eller empiriska frågor.

## 9. Slutspårbarhet

- Nulägesbetyg och luckmatris: bevisplan §2–§3.
- Tekniska beslut: §4–§5.
- Kommersiell metod och ekonomi: §6–§8.
- Genomförande och tester: §9–§10.
- Investeringsbevis/unicorn: §11.
- Ägarbeslut och meningsskiljaktigheter: §12–§13.

Ingen repositorystruktur, befintlig kod, kund, intäkt, genomförd testkörning eller juridisk compliance har antagits.
