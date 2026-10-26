# Skillmatris för Zeus

Version 1, 2026-10-26 (Claude). Matrisen visar vad som finns i dag och vad som saknas. Den visar inte att något är installerat hos en viss agent.

## Begrepp

- **Skill:** en instruktionsfil med trigger, indata, scope, steg, förväntat bevis, stoppvillkor och testfall. Projektets skills ligger i `.claude/skills/`.
- **MCP-åtkomst:** ett verktyg med behörighet, till exempel GitHub, Supabase eller Vercel. Åtkomsten är inte en skill.
- **Modelladapter och runtime:** Växeln, Kain och molnexekveraren. De är kod i repot, inte skills.
- **Zeus egna runtime-skills** ligger i `skills/` i repots rot. Dem använder workern, inte utvecklingsagenterna.

## Verifierat 2026-10-26

**I repot (`.claude/skills/`):**
- `improvement-loop` (obligatorisk);
- `agent-samordning` (obligatorisk för icke-triviala uppgifter);
- `felsokning`;
- `contract-ui-review`;
- `api-katalog`;
- `repo-aterbruk` (tillkom med #249, mergad 19:19 UTC): återbruk av externa repon via det inerta registret `third_party/references/registry.json`.

**I Claudes molnsession:**
- inbyggda skills: `code-review`, `security-review`, `simplify`, `claude-api`, `run` och `deep-research`;
- MCP-åtkomst:
  - GitHub, avgränsat till ett fåtal repon;
  - Supabase (läsning med `list_migrations`, `list_edge_functions` och advisors; SQL bara enligt `ZEUS-UPPDRAG.md`);
  - Vercel.

**Codex (runtime-skills i Codex-miljön, enligt Codex-granskning 5654774714):** verifierade namn är `supabase:supabase` och `supabase:supabase-postgres-best-practices`. Därutöver finns runtime-skills för Pages/GitHub-arbete, dokument, PDF, kalkylblad, presentationer, browserkontroll och Vercel-områden. De är Codex-miljöförmågor och inte filer i repot, så de gäller inte automatiskt för Claude.

**Skillnaden:** repo-lokala skills (`.claude/skills/`) följer med repot och gäller alla agenter som läser dem. Runtime-skills finns bara i den agentens miljö.

## Matris

| Behov (prioritet) | Används nu | Status | Lucka och nästa steg |
|---|---|---|---|
| **NU: Granskning av repo och PR på exakt HEAD** | `code-review`, `security-review` (Claude), `agent-samordning` | Finns | Ingen egen Zeus-skill för ACK bundet till SHA och kravhash. Regeln står i `SAMORDNING-7`/`-8` och i `ZEUS_CONTEXT.md`. Räcker tills vidare. |
| **NU: Systematisk felsökning** | `felsokning` | Finns | – |
| **NU: Supabase/Postgres** (beroendegraf för migrationer, RLS, SECURITY DEFINER/search_path, atomiska reservationer, CAS, lås, idempotens, lease fencing, negativa behörighetstester) | Claude: Supabase-MCP för läsning; `tests/db/selftest.sh` med PG16-stubbar; självtester per migration. Codex: runtime-skills för Supabase och Postgres. | **Repo-lokal skill saknas** (Codex har runtime-skills) | Kunskapen finns spridd i `docs/LESSONS.md` och i självtesterna. Nästa steg: skillen `.claude/skills/supabase-migration/SKILL.md`. Den ska täcka nummerreservation, ordning, ACL-paritet, rollback-prov, advisor-diff och de negativa testerna. Ägare: Claude (DB-ägare). Skillen granskas separat av Codex. |
| **NU: Verifiering och release** (tester på exakt SHA plus kravhash, preview, miljöbundna driftkvitton, rollback; ny HEAD gör ACK ogiltig) | CI med fyra obligatoriska jobb; `docs/DRIFTKVITTO.md` (#234, ej mergad) | Delvis | Ingen skill för driftkvitton. Den ska bygga på #234:s kontrakt när det är mergat. Ägare: Codex, med Claude som granskare. |
| **NU: Utvärdering av agenter och modeller** (frysta Zeus-fall, validering av schema och verktygsanrop, timeout/avbrott/usage, vilka vägar som får väljas, kostnad över alla försök, vem som äger ett omförsöksfel) | Växelns tester (deno och node), `tests/vaxel-accounting.test.mjs` | **Saknas** | Inga frysta utvärderingsfall. Hör till fas 1 och kräver ett eget uppdrag med kostnadsram innan betalda körningar. |
| **NÄSTA: Säker projektimport** (läsande inventering, karantän, skanning av beroenden, hemligheter, licenser och workflows, baslinje, separat tilldelad förmåga, provad rollback) | – | Saknas | Hör till fas 2. Skapas när pilotprojektet väljs. |
| **NÄSTA: Vercel-driftsättning och verifiering** | Vercel-MCP; Codex runtime-skills för deployment, funktioner, miljövariabler och verifiering | Åtkomst och Codex runtime-skills finns | Välj endast den skill uppgiften kräver och verifiera exakt projekt/miljö före mutation. Repo-lokal skill saknas. |
| **NÄSTA: Bästa praxis för React** | Codex runtime-skill `vercel:react-best-practices` | Finns i Codex-miljön | Används bara vid ändringar i TSX. Kommandobryggan är vanilla JS. |
| **NÄSTA: Observability** (trace-korrelation, kvitton) | – | Saknas | Hör till fas 1–3. |
| **SENARE: Betalning, webhooks, support, growth** (signaturkontroll, inbox/outbox, idempotens per affär, behörigheter, avstämning) | Befintliga funktioner för stripe-webhook och utskick | Skill saknas | Först efter grinden i fas 3. |

## Regler

- **Ladda bara de skills uppgiften behöver.** Installera inga nya ramverk och vidga inga behörigheter bara för att en skill saknas.
- **En ny skill skrivs i formatet ovan** och granskas som annan kod. Den registreras här i samma PR.
- **Rapportera aldrig dokumentation som en installerad skill.**
