# Importkarantän: spec för att ta emot ett externt repo (A1–A4)

**Datum:** 2026-11-02
**Underlag:** `docs/plan/PROJEKTMOTTAGNING-AVSTAMNING.md`, luckelistan #5 ("Importkälla i karantän", L) samt A steg 1–4.
**Omfattning:** spec, ingen kod. Varje del anger mål, flöde, datalager, säkerhetskrav, acceptanskriterier, storlek och beroenden.
**Utgångspunkt:** 186 `zeus_projekt_repo_giltigt` ändras inte. Externa repon tas emot som läsbar källa och speglas in i projektets eget repo. Zeus skriver aldrig i något externt repo.

---

## A1. Registrera kandidat från repo-länk eller befintlig sajt

**Mål:** Ägaren anger en repo-URL (eller en sajt som avslöjar sitt repo) och Zeus skapar en importkandidat med förslag på namn och saknade uppgifter, i linje med 110/182:s idéflöde.

**Flöde steg för steg:**
1. Ägaren klistrar in repo-länk i UI:t (eller anger en sajt-URL; Zeus försöker hitta repots länk på sajten, t.ex. GitHub-ikon eller meta-taggar).
2. Zeus validerar URL:en: är det en publikt åtkomlig git-URL (GitHub i första hand)? Publikt eller kräver token?
3. Zeus anropar GitHub API (läsande, med egen app-token enligt `cloud/github_app.py`) för metadata: namn, beskrivning, språk, standardgren, licensfält, storlek, senaste commit.
4. Zeus skapar idékort med `kalla = 'import'`, repo-URL som fält och utkast till saknade fält (namn, beskrivning) markerade som förslag, aldrig belägg (182).
5. Ägaren bekräftar eller justerar fälten innan kandidaten går vidare till A2.

**Datalager (skiss):**
- Fält på `zeus_ideer` (eller motsvarande idékortstabell): `kalla text` ('import' | befintliga värden), `import_repo_url text`, `import_kandidat jsonb` (rå metadata från steg 3, skild från tolkning).
- RPC `zeus_import_kandidat_registrera(repo_url, sajt_url)` → `ide_id`. Markerar alla härledda fält som förslag.

**Säkerhetskrav:**
- Steg 2–3 hämtar bara metadata via API; ingen kloning sker i A1.
- Repots innehåll (beskrivning, README-utdrag) behandlas som data, aldrig instruktioner (198).
- Ägarbevis krävs inte i A1 men kandidaten kan inte gå till A3 utan det (A2).

**Acceptanskriterier:**
- Giltig publik repo-URL ger ett idékort med `kalla = 'import'` och förslagsmarkerade fält inom en minut.
- Ogiltig eller privat URL utan token ger ett tydligt fel som ber om token, inget kort skapas.
- Ingen fil från repot har lästs; bara API-metadata.

**Storlek:** S (ett fält + en RPC + ett formulär).

**Beroenden:** 110/182 idéflöde; `cloud/github_app.py` för token.

---

## A2. Koppla läsbart: spara repo/gren/exakt commit + ägarbevis

**Mål:** En verifierad, läsbar koppling till exakt en commit, med dokumenterat ägarbevis, innan något innehåll hämtas i bulk.

**Flöde steg för steg:**
1. Ägaren väljer gren (förvalt: standardgrenen från A1). Zeus slår upp grenens exakta commit-SHA.
2. Ägarbevis: ägaren visar att den äger källan. Nivåer:
   - Repo ägt av ägarens eget GitHub-konto: OAuth-inloggning eller en engångstoken med läsrätt (`read-only`) som Zeus sparar krypterat.
   - Annans publikt repo: ägaren intygar skriftligen (kryssruta + fritext) att Zeus får spegla innehållet, med hänvisning till repots licens; ägarskap påstås inte, bara läsrätt.
3. Zeus verifierar token mot GitHub API: bara läsrättighet (`repo`-scope utan skriv, eller fine-grained "contents: read") godtas. Skrivåtkomst avvisas uttryckligen.
4. Zeus sparar importkällan: repo, gren, commit-SHA, ägarbevistyp, tokenreferens (krypterad, separat lagring).
5. Zeus gör en första kloning in i projektets eget repo (enligt 186:s regel): källan speglas som en gren eller ett första commit i projektets repo, markerat med ursprung (repo-URL + SHA). Från och med nu arbetar allt vidare mot spegeln.

**Datalager (skiss):**
- Tabell `zeus_importkallor`:
  - `id uuid pk`, `project_id uuid` (satt när idén blir projekt), `ide_id uuid`,
  - `repo_url text not null`, `gren text not null`, `commit_sha text not null`,
  - `agarbevis_typ text` ('eget_repo' | 'publik_lasratt'),
  - `agarbevis_intyg text` (fritextintyget, null vid eget repo),
  - `token_ref text` (pekar på krypterad lagring, aldrig råtoken),
  - `spegel_repo text`, `spegel_commit_sha text` (målet enligt 186),
  - `status text` ('registrerad' | 'verifierad' | 'karantan' | 'godkand' | 'avvisad'),
  - `skapad timestamptz`, `verifierad timestamptz`.
- RPC `zeus_importkalla_koppla(ide_id, gren, agarbevis_typ, agarbevis_intyg, token)` → verifierar token, sparar raden, startar spegling.
- Audit (194 `zeus_audit`) loggar skapande, verifiering och spegling.

**Säkerhetskrav:**
- Token lagras aldrig i klartext i databasen; bara en referens till krypterad lagring (samma mönster som befintliga app-hemligheter).
- Token når aldrig modellkontext; den används bara serverside vid kloning.
- 186 `zeus_projekt_repo_giltigt` ändras inte: spegeln skapas via befintlig provisioneringsväg.
- Commit-SHA låses: senare körningar kan välja att hänga med i källan, men varje baslinje pekar alltid på en exakt SHA.

**Acceptanskriterier:**
- En token med skrivrättigheter avvisas med tydligt fel.
- Källans SHA och spegelns SHA loggas i audit och kan härledas tillbaka till repo-URL:en.
- Projektets egna repo innehåller källans innehåll efter spegling, med ursprungsmarkering.

**Storlek:** M (ny tabell + RPC + tokenverifiering + speglingssteg i provisioneringen).

**Beroenden:** A1; 186; `cloud/github_app.py`/`cloud/provision.py`; 194 audit.

---

## A3. Karantän: inventering, licens- och hemlighetsskanning före modellkontext

**Mål:** Innan någon modell får repots innehåll i sitt kontext ska innehållet vara inventerat, licensklassat och skannat efter hemligheter — i en sandlåda utan nätverkshemligheter och utan att repots egna skript körs.

**Flöde steg för steg:**
1. Karantänen startar automatiskt när A2 speglat in källan. Status: `karantan`.
2. **Inventering** (ren filanalys, ingen modell): filträd, filtyper, storlekar, rader per språk. Verktyg: enkla skanningar (`git ls-files`, filtyp-detektion), inga beroenden installeras.
3. **Licens- och beroendelista:** manifestfiler (package.json, requirements.txt, go.mod, LICENSE, NOTICE m.fl.) tolkas med fasta parser-regler, inte av en modell. Utdata: lista av direkta beroenden med namn, versionsspann och licens om den deklareras; saknad licens markeras `okand`.
4. **Hemlighetsskanning:** regelbaserad skanning (mönster för API-nycklar, privata nycklar, tokens, `.env`-filer, hårdkodade lösenord) över hela trädet inklusive git-historik på den låsta SHA:n. Träffar sparas med fil, rad och mönstertyp — aldrig själva värdet.
5. **Instruktioner som data:** filer som ser ut att vara agent- eller modellinstruktioner (t.ex. AGENTS.md, CLAUDE.md, .cursor/, prompts i kod) flaggas. De får aldrig laddas som instruktioner i Zeus körning; de listas som information för ägaren (198).
6. **Karantänsrapport** sammanställs och sparas. Först när rapporten är klar och hemlighetsskanningen är grön (eller träffarna är hanterade enligt beslut) får innehållet markeras `godkand` och bli läsbart för modeller.
7. **Hantering av träffar:** varje hemlighetsträff blir en post i beslutskön (183/203) med rekommendation (rotera nyckeln, filen exkluderas, innehållet saneras). Licens `okand` eller copyleft-licenser blir också ägarbeslut.

**Datalager (skiss):**
- Tabell `zeus_import_karantan`:
  - `id uuid pk`, `importkalla_id uuid references zeus_importkallor`,
  - `inventering jsonb` (filträd, språk, storlekar),
  - `licenser jsonb` (lista: paket, version, licens),
  - `hemlighetstraffar jsonb` (lista: fil, rad, monstertyp — aldrig värdet),
  - `instruktionsfiler jsonb` (lista: sökväg, typ),
  - `rapport jsonb` (sammanfattning avsedd för ägare och, efter godkännande, modell),
  - `status text` ('pagar' | 'traffar_att_hantera' | 'gron' | 'avvisad'),
  - `skapad`, `klar timestamptz`.
- RPC `zeus_import_karantan_starta(importkalla_id)` (körs av molnkön, 172) och `zeus_import_karantan_las(importkalla_id)` (ägaren/projektet).
- Varje träff skapar en post i beslutskön via befintlig `zeus_agarbeslut_skapa_v2` (203).

**Säkerhetskrav (kärnan i hela specen):**
- **Ingen modell får filinnehåll före grön skanning.** Hela steg 2–5 är deterministiska verktyg (parser-regler, regex/entropi-mönster). Modellen ser bara den färdiga rapporten.
- **Sandlåda:** all skanning körs i `cloud/sandlada.py`-miljön: inga miljövariabler med hemligheter, ingen nätverksåtkomst utöver vad kloningen krävde (redan klar i A2), skrivskyddad montering av källan.
- **Repots skript körs aldrig:** inga `npm install`, inga build-skript, inga git hooks, inga `postinstall`. Kloning sker med hooks avstängda (`git clone --no-hooks` motsvarande); manifestfiler tolkas som text.
- **Skyddsregler 203 gäller:** "hemlighet i svar" (`zeus_skyddsregler`, träffen dold i `cloud/skydd.py`) omfattar även karantänrapporten — träffvärden maskeras överallt, även i audit.
- **Git-historik skannas** på den låsta SHA:n, eftersom hemligheter ofta ligger i äldre commits.
- Token från A2 finns inte i sandlådans miljö.

**Acceptanskriterier:**
- Ett testrepo med en planterad falsk nyckel ger träff med fil+rad men aldrig nyckelvärdet i rapport, audit eller loggar.
- Ett repo med `postinstall`-skript passerar karantänen utan att skriptet exekverats (verifierat via att inga nätverksanrop eller processer startats i sandlådaloggen).
- Innehåll är otillgängligt för modellverktyg (filsök, kontextladdning) tills `status = 'gron'`.
- AGENTS.md-liknande filer listas som instruktionsfiler och laddas inte som instruktioner.

**Storlek:** M (återanvänder sandlådan; nytt flöde + tabell + regelverk; skanningsreglerna är den största arbetsinsatsen).

**Beroenden:** A2; `cloud/sandlada.py`; 203 skyddsregler och beslutskö; 172 molnkö; 194 audit; 198 (instruktioner är data).

---

## A4. Baslinje: bygg/test i begränsad miljö med dokumenterade fel, kostnad och återställningsväg

**Mål:** Efter grön karantän: bevisa vad repot faktiskt gör. Bygg och testa i begränsad miljö, dokumentera utfall (även misslyckande), kostnad och vägen tillbaka.

**Flöde steg för steg:**
1. Ägaren (eller Zeus förslag, godkänt av ägare) anger byggkommando och testkommando utifrån karantänens inventering — aldrig repots egna skript direkt; kommandona formuleras explicit (t.ex. `npm ci --ignore-scripts && npm run build`).
2. Sandlådan startas i striktare läge: tidsgräns, minnes-/CPU-gräns, ingen nätverksåtkomst utom en deklarerad tillåtelselista (paketregister om installation behövs), inga hemligheter i miljön.
3. Bygg körs, sedan test. Allt utfall fångas: exitkod, loggar (trunkerade), varaktighet.
4. **Dokumenterade fel:** vid misslyckande sparas felsignaturen och en kort, mänsklig sammanfattning. Baslinjen får vara "bygger inte" — det är ett giltigt utfall som ägaren får besluta om.
5. **Kostnad:** körningens tid och resursförbrukning räknas om till kostnad och bokförs på projektet (192 `zeus_cell_ekonomi`), inom månadstaket 2 500 kr (beslut 2026-11-02).
6. **Återställningsväg:** baslinjen pekar på den speglade SHA:n; återställning innebär att projektets repo återställs till denna exakta spegelcommit (136 deploymentpin-mönstret), med kvitto (143). Om baslinjen senare leder till en verifierad deployment blir återställningsvägen: tillbaka till senast verifierade deployment.
7. Baslinjerapporten sparas som bevis (194 audit, 203 `zeus_bevis`-mönster) och blir underlag för BRIEF och kontraktet (A 5–6, utanför denna spec).

**Datalager (skiss):**
- Tabell `zeus_import_baseline`:
  - `id uuid pk`, `importkalla_id uuid references zeus_importkallor`,
  - `byggkommando text`, `testkommando text`, `tillatna_natverk jsonb`,
  - `bygg_status text` ('ok' | 'fel' | 'timeout'), `test_status text`,
  - `felsignatur text`, `felsammanfattning text`, `logg_ref text`,
  - `kostnad_ore int`, `varaktighet_sek int`,
  - `spegel_commit_sha text not null`, `aterstallning_ref text`,
  - `skapad timestamptz`.
- RPC `zeus_import_baseline_starta(importkalla_id, byggkommando, testkommando)` och `zeus_import_baseline_aterstall(importkalla_id)` (återställning med kvitto enligt 143).

**Säkerhetskrav:**
- Samma sandlådekrav som A3, plus uttrycklig tids- och resursgräns och nätverkstillåtelselista.
- Bygg- och testkommandon är ägargodkända textsträngar; inget i repot (Makefile, scripts-fält) exekveras automatiskt.
- Kostnaden bokförs före körning reserveras (mönster från 201 `zeus_modell_budget`) så att baslinjen inte kan spränga månadstaket.
- Loggar saneras genom 203:s skyddsregler innan de sparas eller visas.

**Acceptanskriterier:**
- Ett byggbart testrepo ger baslinje med `bygg_status = 'ok'`, sparad kostnad och fungerande återställning till spegelcommit med kvitto.
- Ett repo som inte bygger ger `bygg_status = 'fel'` med felsignatur och sammanfattning — inget kraschar, ägaren får beslutspost.
- Timeout respekteras och rapporteras som eget utfall.
- Kostnaden syns i projektets ekonomi (192).

**Storlek:** M (återanvänder sandlåda, 136 och 143; ny tabell + orkestrering + kostnadsbokföring).

**Beroenden:** A3 grön; `cloud/sandlada.py`; 136 deploymentpin; 143 kvitto; 192/201 ekonomi; 194 audit.

---

## Gemensamma beroenden och ordning

- A1 → A2 → A3 → A4 är en strikt kedja; A4 startar aldrig utan grön karantän.
- Hela kedjan (luckelista #5) bedöms **L** sammantaget; delarna är S/M/M/M var för sig och kan levereras i fyra PR:er i ordning.
- Prövas första gången på nästa projekt som tas över (piloten Polymorphic AI Engine prövar kontrakt och synlighet, inte importen — beslut 2026-11-02).
- Alla steg loggar till 194 `zeus_audit`; alla ägarbeslut går genom 183/203:s beslutskö.

## Vad vi INTE bygger

- **Generell Drive-import** — källor utöver GitHub väntar (UPPDRAG.md bilaga 4: GitHub först, Drive senare).
- **Skrivåtkomst till externa repon** — Zeus läser källan och speglar den; push, PR eller webhooks mot källan byggs aldrig. 186 ändras inte.
- **Automatisk uppföljning av källan** — ingen kontinuerlig synk; varje ny commit från källan kräver ett nytt A2-beslut.
- **Exekvering av repots kod utanför A4:s ägargodkända kommandon** — inga automatiska installationer, inga hooks, inga dev-servrar.
- **Modellbaserad kodgranskning av hela repot i karantänen** — inventering och skanning är deterministisk; modellengagemang sker först efter grön karantän, via befintliga flöden (byggplan 185).
- **Stöd för privata repon utan ägarbevis** — ingen token, ingen import.
