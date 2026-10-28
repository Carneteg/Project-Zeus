# Migration 172 i drift (2026-10-28)

**Migration:** `172_moln_kokopplad_start.sql`. Den inför kökopplad molnstart: ett väntande uppdrag kan begära en körning av molnexekveraren, högst en åt gången, inom ett månadstak.

**Källa:** main `2481165`, som är squash av #287. Codex godkände den granskade headen `144d202`, och CI var grön.

**Fil:** sha256 `fb46f8f5dc7ab5e7639a3872e791f19b89950f75d1d482b3fcb8f736896aa92a`.

**Ja:** Tobias svarade 2026-10-28: "ja för 287 och ja för 172". Det ja:et gäller merge av #287 och drift av 172, och det gäller exakt den version som Codex godkände.

**Ingen aktivering vid installationen:** `exekverare.molnet` var `false`, och ingen inställning, flagga eller exekverare ändrades. Tobias gav senare ett separat ja, och molnet slogs på 13:43:36 UTC (se Aktivering).

## Driftordning

`STATUS.json` säger: "Kör efter 171 … Om 131 redan är i drift måste zeus_moln_nasta_uppdrag få 131:s villkor".

- 171 är i drift (`20261028055714 171_projektmal`).
- 131 är inte i drift. Därför behövs inget tillägg i `zeus_moln_nasta_uppdrag`.

## Provkörning

Provkörningen gjordes med `execute_sql` i produktionen och rullades tillbaka. Den bestod av:

1. `begin`
2. filen ordagrant
3. `select … from zeus_selftest_moln_kokopplad()`
4. `rollback`

Texten var identisk med filen på main; den enda skillnaden var den avslutande nyraden.

**Resultat:** 13/13 ok.

**Kontroll efteråt:** tabellen `zeus_moln_korningar`, funktionen `zeus_moln_svep()` och cron-jobbet `zeus-moln-svep` fanns inte. Ingenting sparades.

Självtestet stänger av dispatch i sin egen transaktion (`zeus.moln_dispatch_av`), så inget anrop gick till GitHub.

## Drift

Migrationen installerades med `apply_migration` och samma text som filen:

- version: `20261028131727`
- namn: `172_moln_kokopplad_start`

## Kontroll efteråt (2026-10-28, cirka 13:18 UTC)

- **Lagrad SQL-text:** `schema_migrations.statements` har 1 sats och inga CR-tecken. Texten plus filens avslutande nyrad ger sha256 `fb46f8f5…aa92a`, alltså exakt filens.
- **Självtest i drift:** `select * from zeus_selftest_moln_kokopplad()` gav 13/13 ok. Allt rullas tillbaka i funktionen.
- **Inga rester från självtestet:** 0 exekverare med namnet `selftest-172-pc` och 0 uppdrag med `[TEXTLÄGE] självtest 172`.
- **Läge:**
  - `exekverare.molnet` är `false`, `moln.ore_per_minut` är 8 och `moln.tak_sek_per_manad` är 100.
  - `exekverare.via_vaxel` är `true` och `nodstopp` är `false`; båda är oförändrade.
  - `zeus_moln_korningar` har 0 rader.
  - Inga `moln_*`-händelser har kommit in i `agent_events`.
- **Exekverare:** oförändrade. `zeus-cloud` är påslagen. `tobias-pc-1`, `kain-gateway` och två canary-exekverare är avstängda.
- **Svepet:** cron-jobbet `zeus-moln-svep` är aktivt (`* * * * *`). När molnet är av ger svepet ingen begäran och ingen logg (`molnet_av` loggas inte).
- **Säkerhetsrapport (security advisors):**
  - Två nya varningar från 172, i kategorin `function_search_path_mutable`: `zeus_moln_timeout_min()` och `zeus_moln_omforsokbar(text)`.
    - Båda är `immutable` SQL-hjälpfunktioner utan tabellåtkomst, och ingen av dem är security definer.
    - `anon` och `authenticated` har inte rätt att anropa dem.
    - Inget stopp. De rättas med `set search_path = public` i nästa migration som rör 172.
  - Inga nya fynd i `rls_enabled_no_policy`, som fortfarande har 12. `zeus_moln_korningar` har RLS med ägarpolicy.
  - Inga nya fynd i `authenticated_security_definer_function_executable`, som fortfarande har 90. Ingen av 172:s funktioner är körbar för `authenticated`.
- **Prestandarapport (performance advisors):**
  - Inga fynd för 172.
  - Främmande nyckeln `task_id` täcks av indexet `zeus_moln_korningar_per_forsok`.
- **Edge-funktioner:** 172 ändrar ingen edge-funktion.

Läget ovan gäller installationen (13:17–13:18 UTC). Aktiveringen kom senare och beskrivs nedan.

## Aktivering (2026-10-28 13:43 UTC)

**Ja:** Tobias svarade 2026-10-28 på listan över återstående steg (1 token, 2 miljön, 3 `exekverare.molnet`): "kör 2 o 3" och "1 skall va löst". Ja:et gäller kontrollen av miljön och påslaget av `exekverare.molnet`.

**Kontroller före påslaget:**
- **Token:** `vault.decrypted_secrets` har 1 post `zeus_github_dispatch`, skapad 2026-10-28 09:11:58 UTC, med längd ≥ 20. Värdet visades inte.
- **Miljön `zeus-cloud`:** körning 21 av `zeus-cloud-run.yml` (40655519073) skapades 08:15:44 och jobbet startade 08:15:48. Det gav ingen väntan på godkännande. Workflowen på main (`3e6262f`) har ingen annan spärr.
- **Inga hinder:** `zeus_moln_hinder()` gav null.
- **Kön:** 12 väntande uppdrag i arbetsytan zeus.

**Påslag:** `update zeus_installningar set varde = 'true' where nyckel = 'exekverare.molnet'` kördes 13:43:36 UTC. Ändringen loggas i `zeus_installning_logg` med aktör `sql`. Inga andra inställningar ändrades.

**Första körningarna:**

| Körning | Begärd | Startad (GitHub run) | Avslut | Uppdrag |
|---|---|---|---|---|
| `315e38b6…` | 13:44:00, dispatch HTTP 204 | 13:44:41 (40699142106) | `klar` 13:46:03, 81 s, 0,16 kr | `completed` |
| `4b732919…` | 13:46:03, direkt efter avslutet | 13:46:40 (40699463236) | pågår vid kontrollen 13:46:57 | `running` |

Hela kedjan fungerar alltså i drift: begäran, dispatch, `zeus_moln_start`, claim, körning, `zeus_moln_klar` och nästa begäran.

**Att följa upp:** körning `315e38b6…` loggade `cloud_checkpoint_failed` (`APIError`, `requires_owner: true`, `task_status_unchanged: true`) efter att uppdraget var klart. Uppdragets status påverkades inte. Orsaken utreds separat.

**Stoppa:** sätt `exekverare.molnet` till `false` eller slå på nödstoppet. Båda stoppar nya starter, och en körning som redan är begärd avbryts vid start (`stoppad_fore_start`).

## Avvikelse som noterades

Avvikelsen från kvitto 171 står kvar: produktionens migrationslista innehåller 162–170, men `STATUS.json` har 160–170 under `ej_i_drift`. Den här PR:en flyttar bara 172.
