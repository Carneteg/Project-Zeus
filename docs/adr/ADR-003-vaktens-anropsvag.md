# ADR-003: Vaktens anropsväg till Claude Code och Codex

- **Status:** Utredning. Rekommendation i två steg; inget är byggt eller aktiverat. Tobias beslutar.
- **Datum:** 2026-10-29
- **Utfört av:** PandaOS
- **Underlag:** lokala CLI-versioner och hjälpkommandon, Växelns providerregister, pristabellen och kontrakten i `docs/SAMARBETE.md`. Inga betalda modellanrop gjordes.

## Frågan

Kan Zeus-vakten starta Claude Code och Codex själv — utan att bryta MODELLRUTT-1 (anropsväg, prissnapshot, budgetreservation och återrapporteringskanal) eller säkerhetsgrindarna?

## Verifierat på maskinen 2026-10-29

| Vad | Resultat |
|---|---|
| Claude Code | `claude 2.1.296`. Icke-interaktivt läge: `-p/--print`, `--output-format json`, `--permission-mode`, `--allowedTools`, `--settings` och `--bare` (läget läser endast API-nyckel, aldrig OAuth). |
| Codex | `codex-cli 0.159.3`. Icke-interaktivt läge: `codex exec`, `-s read-only` / `workspace-write`, `--json`, `--worktree`, `--ephemeral`, `-C` och `-o`. |
| Inloggning | Claude: credential-fil finns och `ANTHROPIC_API_KEY` är satt. Codex: `auth.json` finns och `OPENAI_API_KEY` är satt. Inga värden lästes, skrevs eller loggades. |

## Verifierat i repot

- **Anthropic och OpenAI är registrerade leverantörer** i Växeln (migration 038) med API-format `anthropic_messages` respektive `openai_chat`.
- **Växeln är en proxy för enskilda anrop.** Den reserverar kostnad, läser prissnapshot och avräknar — men den kör ingen agentloop och kan därför inte driva Claude Code eller Codex.
- **Priserna finns i `zeus_model_prices`** (SEK per miljon tokens, med kontroll-datum). CLI:nas modellnamn måste mappas till rätt prisrad innan en körning kan budgeteras.
- **VAKT-1–6** (PR #308) säger att vakten inte får fatta ägarreserverade beslut. En anropsväg får aldrig kringgå budgettaket.

## Slutsats

- **Tekniskt: ja.** Båda CLI:na kan köras icke-interaktivt på PC:n i dag.
- **Ekonomiskt: inte än.** CLI:n anropar leverantören direkt och går därför förbi Växelns reservation och prissnapshot. Utan en mät- och reservationswrapper uppfyller anropet inte MODELLRUTT-1 och kan spränga 500 kr-taket.
- **Governance: skrivande agent utan uppsikt är en stor befogenhetsökning.** Rekommendationen är därför att först bygga en **läsande** anropsväg.

## Rekommendation i två steg

### Steg 1 — läsande granskning (bygg, låg risk)

- Vakten startar `codex exec -s read-only --json` i en tillfällig worktree, eller `claude -p` med `--allowedTools` begränsat till läsverktyg.
- Endast granskning: läsa diff och rapportera fynd. Ingen skrivning, ingen push, ingen hemlighet i barnprocessens miljö.
- Hård tidsgräns, processdöd av hela processträdet, utdata till logg och nödstoppskontroll före start.
- **Kostnad:** ett maxbelopp reserveras i budgetliggaren före körningen. Efteråt läses faktisk usage från JSON och avräknas. Saknas usage behålls reservationen och körningen stoppas.
- Detta ger punkt 3 (kompletterande granskning) på riktigt utan att ge vakten skrivrätt.

### Steg 2 — skrivande byggning (senare, nytt ägarbeslut)

- Endast i egen gren och worktree, aldrig `main`. Vakten skapar PR och den normala granskningen gäller.
- Först när steg 1 visat korrekt kostnadsmätning och att inga hemligheter kan nås.
- **Rekommendation: vänta.**

## Måste verifieras före steg 1

- [ ] Ett litet betalt prov (tak 20 kr) som visar att JSON-utdata innehåller usage/kostnad för båda CLI:na.
- [ ] Mappning från CLI-modell till rad i `zeus_model_prices`.
- [ ] Att barnprocessen inte ärver `SUPABASE_SERVICE_ROLE_KEY`, andra Supabase-nycklar eller hemligheter.
- [ ] Att `read-only` faktiskt nekar en avsiktlig skrivning i worktreen.
- [ ] Att nödstoppet stoppar en pågående körning inom rimlig tid på Windows.
- [ ] Att kostnaden per granskning ryms i 500 kr/månad; annars begränsas antalet körningar.

## Risker

- **Prompt-injektion:** CLI:n läser repotext. En instruktion i en PR eller ett dokument kan påverka den. Kör read-only och behandla utdata som förslag, aldrig som beslut.
- **Hemligheter:** CLI:n kan läsa `.env` om den får. Miljön och arbetskatalogen måste rensas; `.env` får aldrig vara läsbar för barnprocessen.
- **Kostnad:** utan reservation kan en lång körning kosta oöverskådligt. Hård tidsgräns och maxbelopp krävs.
- **Konto och villkor:** automation måste vara tillåten för vald autentisering. Använd API-nyckel i `--bare`-läge för Claude.
- **Windows:** processdöd av en kedja av barnprocesser måste provas; båda CLI:na kan starta egna undermedvetna processer.

## Öppna frågor

- Ska granskningen köras med Claude, Codex eller omväxlande?
- Ska kostnaden bokföras i `zeus_vaxel_log` eller i en egen tabell?
- Ska steg 1 vara en del av vakten eller ett separat kommando som vakten anropar?
- Vilket maxbelopp per granskning och per månad?

## Beslut

Tobias beslutar om steg 1. Ingen implementation ingår i denna ADR.
