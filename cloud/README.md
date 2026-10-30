# Molnexekveraren: godkänd för manuella körningar

> **Gällande läge 2026-10-19.** Tobias sa ja till BO-ZEUS-03 ("Ja, aktivera BO-03").
> Med den här PR:en blir `EXECUTION_APPROVED = True`. Molnet har ännu inte kört något
> uppdrag; testkörningen följer `docs/cloud/TESTKORNING-2026-10-19.md` (PR #34).
> Gaten heter BO-ZEUS-03 i [byggordningarna](../docs/build-orders/INDEX.md).
> Kapacitetsnivån står i [kapacitetsregistret](../docs/KAPACITETSREGISTER.md), nummer 7.
>
> Avsnitten om granskningen 2026-10-12 och "Återstår" nedan är **historik**. Sedan
> dess är checkpointtabellen (047) och växeln som modellväg i drift, och
> beroendena är låsta (#32).

`EXECUTION_APPROVED = True` sedan Claudes granskning 2026-10-19
(`docs/cloud/GRANSKNING-2026-10-19.md`) och Tobias beslut. Det gäller bara
manuella körningar: workflowen startas för hand och tar ett uppdrag per körning.
Ingen miljövariabel eller CLI-flagga läser spärren; bara en kodändring kan
stänga den igen (`False` stoppar `main()` före konfiguration och registrering).
Testkörningen och verifieringen beskrivs i `docs/cloud/TESTKORNING-2026-10-19.md`.
Molnet räknas inte som fungerande förrän den är verifierad.

## Historik: granskningspaketet 2026-10-12

### Rättat mot granskningen 2026-10-12

| Punkt | Ändring |
|---|---|
| B1 | Använder workerns `start_heartbeat_thread` och 042-hjärtslaget. Ett tappat lås avbryter uppdraget. Tråden stoppas innan `release_lock` i `finally`, även vid tom kö, avstängd worker och undantag. |
| B2 | Checkpoint har eget felblock. `cloud_checkpoint_failed` syns i Kommandobryggans händelser; ett klart uppdrag skrivs aldrig om. Workerns statusskrivningar är bundna till `owner=wid`, även för gamla uppdragsmallar. |
| B3 | Bara `docs/cloud/KONTEXT.md` (max 8 000 tecken) läggs till målet. SAMARBETE och LESSONS läses inte av runtime. Filskrift begränsas till `docs/cloud/`, läsning till den och delad kod/kontrakt; inga andra projektdokument. Shell är avstängt. |
| V1 | Aktiv PC kontrolleras före molnregistrering. En senare krock i databasens atomiska claim loggas som `cloud_blocked_other_executor` och ger exit 0. Molnets gamla heartbeat gör inte att PC:n spärras i två minuter efter avslut. |
| V2 | Konflikten markeras på raden med `konflikt_at`/`konflikt` enligt 047 och loggas som `cloud_checkpoint_conflict` med hash och `requires_owner`. GitHubs fil behålls och andra filer återställs. Konfliktens gamla checkpoint skrivs inte över. |
| V3 | Endast filer ändrade under uppdraget sparas. Gränserna moln.checkpoint_fil_max_kb, moln.checkpoint_totalt_max_kb och 1 000 filer gäller uppdragets nya checkpoint. Oförändrat innehåll hashas som ström; hela produkten har inget sådant tak. Sparade checkpoints hämtas med sidindelning. |

Worker/agent har två valfria argument för att undvika globala monkeypatchar:
`run_task(..., runner=...)` och `run_agent(..., tool_policy=...)`. PC:ns vanliga
anrop är oförändrade. `start_heartbeat_thread(..., stop_event=...)` returnerar
tråden; vid osäkert hjärtslag i molnet markeras låset förlorat och tråden slutar.
Om en hjärtslagstråd inte går att stoppa avaktiveras just molnworkern innan låset
släpps. Ägaren måste då bedöma återaktivering.

34 tester täcker bland annat status efter checkpointfel, tappat lås, 042-RPC,
stopp före släpp, krock med PC:n, konflikt per fil, sidindelning, mer än 80 000
tecken i SAMARBETE, projektisolering och ett oförändrat träd större än 5 MB.
Preflight kräver inga nycklar och gör inga databasskrivningar. Workflowens
timeout är 30 minuter, större än adaptorns framtida 20-minutersfönster.

### Återstod hos Claude och Tobias (2026-10-12)

- **Ny Claude-granskning:** detta paket ger inget takeover-godkännande.
- **Checkpointmigration (Claude):** `zeus_cloud_files` behöver `path` som
  primärnyckel, `content`, `content_sha`, nullable `base_sha`, `source_commit`
  och `updated_at`, med sökvägs-/storleksspärr, bara zeus och RLS utan
  webbläsarpolicyer. Branch, torrkörning, drift och advisors enligt repots regler.
  Migration 047 har nu konfliktkolumner och metadata-vyn zeus_moln_filer; den
  väntar på branch/drift. Sites-access listar bara metadata-vyn, inte delete
  på zeus_cloud_files. Ägarens borttagningsåtgärd i UI behöver det kontraktet.
  Ingen sådan RPC eller åtkomst hittas på.
- **B4 (Tobias):** GitHub Environment, skydd, CODEOWNERS och nycklar hanteras
  av Tobias. Inga secrets skapade, kopierade eller efterfrågade av detta paket.
- **B5 (Claude):** växeln och workeranslutningen till den återstår. Den gamla
  `validate_config` är därför inte en installationsanvisning; runtime-spärren
  ligger före den. Ingen Anthropic- eller annan leverantörsnyckel ska läggas i
  GitHub. Miljön får sin service_role först genom Tobias skyddade setup.

## Takeover först efter granskning och ägarbeslut (gäller fortfarande)

1. Claude godkänner ny granskning, checkpointmigration och växelanslutning.
2. Tobias godkänner budget och skyddad GitHub-miljö. Ingen repo-hemlighet används.
3. Preflight körs utan att registrera en worker eller ta uppdrag.
4. `tobias-pc-1` får `enabled = false` i databasen **innan** molnet slås på.
   Tobias stänger PC-workern och avinstallerar autostart (gjort; startfilerna togs bort ur repot 2026-10-29).
5. Ett isolerat testuppdrag och nödstopp verifieras. Transporttest heter
   `done_test`, aldrig `completed`.
6. Först efter ett godkänt riktigt uppdrag beslutas ett schema. Runnerkostnaden
   ska vara godkänd och bokföras; inget schema eller köp ingår i granskningspaketet.

Runtime läser båda storleksgränserna ur zeus_installningar innan claim.
Saknas 047 eller giltiga gränser tas inget uppdrag. Databasens totala
lagringsspärr kringgås aldrig; fullt checkpointlager blir en separat
cloud_checkpoint_failed-händelse, inte ett misslyckat arbetsresultat.

## Uppdatering 2026-10-18: moln utan lokal PC

PR #10 förbereder modellväxeln som enda modellväg i molnet. Förkontrollen
kräver bara Supabase servernyckel i den skyddade miljön och nekar
`ANTHROPIC_API_KEY`, `OPENAI_API_KEY` och `AGENT_MODEL_RESEARCH`.
Den verifierar `exekverare.via_vaxel=true` samt aktiv Zeus-arbetsyta
med `vaxel_pa=true` före registrering och claim. Dessa inställningar och
checkpointtabellen är i drift.

`.github/workflows/zeus-cloud-run.yml` är enbart manuell och kör bara på
main genom `zeus-cloud`-miljön. Den installerar den låsta listan
`requirements-cloud.txt` med `--require-hashes` (M1, PR #32).
`.github/CODEOWNERS` föreslår Tobias som kodägare; skyddet träder inte i
kraft förrän branch protection har aktiverats.

Se `docs/cloud/MOLNDRIFT.md` för kostnadsgrind, händelsestyrd start,
engångskonfiguration och separat byggmiljö. Den gamla PC-workern får inte
tas bort innan ett verkligt test och nödstopp har fungerat i molnet.
