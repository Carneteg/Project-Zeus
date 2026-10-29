# ADR-003: Vaktens anropsväg till Claude Code och Codex

- **Status:** Utredning. Rekommendation i två steg; inget är byggt eller aktiverat. Tobias beslutar.
- **Datum:** 2026-10-29
- **Utfört av:** PandaOS
- **Underlag:** lokala CLI-versioner och hjälpkommandon, Växelns providerregister, pristabellen och kontrakten i `docs/SAMARBETE.md`. Inga betalda modellanrop gjordes under utredningen.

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
- **De föreslagna VAKT-1–6** (PR #308, ännu inte mergad) säger att vakten inte får fatta ägarreserverade beslut. En anropsväg får aldrig kringgå budgettaket.

## Erfarenhet från de två lokala granskningarna samma dag

Efter utredningen kördes två read-only-granskningar av Codex CLI på ägarens uttryckliga begäran: PR #308 och PR #311. De använde 57 171 respektive 111 238 tokens, skrev inga filer och gav konkreta fynd. Det visar att anropsvägen fungerar tekniskt, men inte att budgetgrinden gör det: ingen reservation fanns och kostnaden bokfördes inte i liggaren. Undantaget var begränsat till 20 kr; den faktiska kostnaden måste verifieras mot fakturan innan något mer körs.

## Slutsats

- **Tekniskt: ja.** Båda CLI:na kan köras icke-interaktivt på PC:n i dag.
- **Ekonomiskt: inte än.** CLI:n anropar leverantören direkt och går därför förbi Växelns reservation och prissnapshot. Utan en mät- och reservationswrapper uppfyller anropet inte MODELLRUTT-1 och kan spränga 500 kr-taket.
- **Governance: skrivande agent utan uppsikt är en stor befogenhetsökning.** Rekommendationen är därför att först bygga en **läsande** anropsväg.

## Rekommendation i två steg

### Steg 1 — läsande granskning (bygg, låg risk)

- Vakten startar `codex exec -s read-only --json` i en tillfällig worktree, eller `claude -p` med `--allowedTools` begränsat till läsverktyg.
- Endast granskning: läsa diff och rapportera fynd. Ingen skrivning, ingen push, ingen hemlighet i barnprocessens miljö.
- Hård tidsgräns, processdöd av hela processträdet, utdata till logg och nödstoppskontroll före start.
- **Kostnad:** ingen körning får starta förrän grind G1 är uppfylld (nedan): modell och version pinnad, modell→prisrad verifierad, reservation och tak på plats i en namngiven liggare, och en definierad rapporteringskanal. Efteråt läses faktisk usage från JSON och avräknas. Saknas usage behålls reservationen och körningen stoppas. Provet på 20 kr är ett förslag, inte en autorisation.
- Detta ger punkt 3 (kompletterande granskning) på riktigt utan att ge vakten skrivrätt.

### Grind G1 — före första körningen

1. Modell och version pinnade.
2. Mappning från CLI-modell till rätt rad i `zeus_model_prices`, med kontroll-datum.
3. Reservation och tak på plats: varje körning reserverar ett maxbelopp före anropet, med tak per körning och per månad.
4. Återrapporteringskanal definierad: var den faktiska kostnaden bokförs och vem som verifierar den.
5. Aggregerat utrymme under 500 kr/månad redovisat. 500 kr gäller hela Zeus; ingen separat pott för denna funktion.
6. Tobias har uttryckligen godkänt provbeloppet och det återstående utrymmet.

Utan G1 står modellerna endast i kön enligt MODELLRUTT-1.

### Steg 2 — skrivande byggning (senare, nytt ägarbeslut)

- Endast i egen gren och worktree, aldrig `main`. Vakten skapar PR och den normala granskningen gäller.
- Först när steg 1 visat korrekt kostnadsmätning och att inga hemligheter kan nås.
- **Rekommendation: vänta.**

## Måste verifieras före steg 1

- [ ] Grind G1 uppfylld: pinnad modell, verifierad prisrad, reservation och tak, rapporteringskanal, aggregerat utrymme och ägarens godkännande.
- [ ] Ett litet betalt prov (tak 20 kr, först efter G1) som visar att JSON-utdata innehåller usage/kostnad för båda CLI:na.
- [ ] Dedikerad isolerad identitet och arbetskatalog; ingen ärvd miljö; `.env` och nycklar oåtkomliga för barnprocessen.
- [ ] Begränsad egress: bevis att en körning inte kan nå externa adresser utanför en tillåten lista.
- [ ] Bevis att `read-only` nekar skrivning, och att ett avsiktligt försök att skicka en lokal fil vidare nekas eller upptäcks.
- [ ] Processträdsdöd: hela trädet avslutas inom ett definierat antal sekunder på Windows.
- [ ] Nödstoppet stoppar en pågående körning inom rimlig tid.
- [ ] Att kostnaden per granskning ryms i 500 kr/månad; annars begränsas antalet körningar.

## Risker

- **Prompt-injektion:** CLI:n läser repotext. En instruktion i en PR eller ett dokument kan påverka den. Kör read-only och behandla utdata som förslag, aldrig som beslut.
- **Read-only är inte exfiltrationsskydd:** en läsande agent kan läsa filer den kommer åt och skicka dem vidare om nätverk finns. Egress måste stängas, inte bara skrivning.
- **Hemligheter:** CLI:n kan läsa `.env` om den får. Miljön och arbetskatalogen måste rensas; `.env` får aldrig vara läsbar för barnprocessen. CLI:ns egen nyckel får bara finnas i barnprocessens miljö, aldrig i repo eller logg.
- **Kostnad:** utan reservation kan en lång körning kosta oöverskådligt. Hård tidsgräns och maxbelopp krävs.
- **Konto och villkor:** automation måste vara tillåten för vald autentisering. Använd API-nyckel i `--bare`-läge för Claude.
- **Windows:** processdöd av en kedja av barnprocesser måste provas; båda CLI:na kan starta egna undermedvetna processer.

## Öppna frågor

- Ska granskningen köras med Claude, Codex eller omväxlande?
- Ska kostnaden bokföras i `zeus_vaxel_log` eller i en egen tabell?
- Ska steg 1 vara en del av vakten eller ett separat kommando som vakten anropar?
- Vilket maxbelopp per granskning och per månad?

## Beslut

Tobias beslutar om steg 1. Ingen körning är godkänd: G1 och provbeloppet måste godkännas först. Ingen implementation ingår i denna ADR.
