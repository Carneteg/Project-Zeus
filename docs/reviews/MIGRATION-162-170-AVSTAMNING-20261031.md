# Migrationerna 162–170: avstämning av drift utan kvitto (2026-10-31)

**Uppdrag:** Tobias 2026-10-31: "gör detta nu", alltså att utreda vem som installerade 162–170 och skriva kvitton, utan att ändra något i databasen.

**Avvikelsen:** Produktionen har haft 162–170 sedan 2026-10-25 och 2026-10-27, men `STATUS.json` hade dem under `ej_i_drift`, och det fanns inget kvitto. Avvikelsen togs upp i #143 (kommentar 6462016163, 2026-10-28). Tobias minns inte att han sa ja till 163–170. Ingen part har svarat på vem som installerade dem.

**Metod:** Bara läsning, inga skrivningar i produktionen:
- `supabase_migrations.schema_migrations`;
- md5 av den lagrade SQL-texten jämförd med filerna på main `4de6be2`;
- git-historiken för filerna;
- nattens självtester i `zeus_selftest_logg`;
- säkerhetsrapporten (advisors);
- Claude-sessionens egen logg över `apply_migration`.

## Vad som finns i drift

| Migration | Version (UTC) | Lagrad SQL = filen (md5) | Filen på main före installationen |
|---|---|---|---|
| 162_projektfiler_ai_kontext | 2026-10-25 18:34:10 | ja, `9bc9b7f1…` | ja, #227 mergad 18:32:34 |
| 163_zeus_styrkontrakt | 2026-10-27 16:50:58 | ja, `7408719d…` | ja, `3e34740` 06:28 |
| 164_vaxel_osaker_alla_klasser | 2026-10-27 16:51:09 | ja, `fa8ed6f2…` | ja, `fde7b9b` 06:26 |
| 165_moln_exakt_filpolicy | 2026-10-27 16:51:12 | ja, `c2d98139…` | ja, `fd03d87` 2026-10-26 |
| 166_kain_unknown_cost_null | 2026-10-27 16:52:00 | ja, `22605424…` | ja, `fde7b9b` 06:26 |
| 167_v5_budget_idempotens | 2026-10-27 16:52:02 | ja, `d02b5f8d…` | ja, `3e9ae02` 07:14 |
| 168_kain_delivery_replay | 2026-10-27 16:52:17 | ja, `edee4f1f…` | ja, `e90fae6` 08:44 |
| 169_retire_kain | 2026-10-27 16:57:20 | ja, `a04f1d93…` | ja, `aae58ed` 10:26 |
| 170_v5_rattning | 2026-10-27 16:57:22 | ja, `44822132…` | ja, `1327664` 12:01 |

Alla nio är byte för byte de mergade filerna. Ingen avviker från main.

## Det som inte finns i drift

**160 och 161 är inte installerade**, trots att driftordningen kräver kedjan 160 → 170.
- **160** är en rättelse av historiken för dialogändringen. Ändringen ligger redan i drift under 159, och 160 lägger bara till en egen post i migrationshistoriken.
- **161** är Kimi Swarm v1, som bygger på Kain. 169 har pensionerat Kain, så 161 kan inte installeras i den form den har. Driftordningen för 169 varnade för just detta.

Båda står kvar under `ej_i_drift`.

## Vem installerade

Det går inte att fastställa med de spår som finns:
- **Konto:** `created_by` är `tobias.carneteg@gmail.com` för alla nio. Det betyder bara att Tobias konto (eller en token på det) användes. Det var inte en anonym nyckel.
- **Denna Claude-session:** loggen över `apply_migration` har inga installationer mellan 2026-10-19 och 2026-10-28.
- **Namnen:** de nio har filnamnet som namn (`163_zeus_styrkontrakt`). Den här sessionen döper sina installationer efter innehåll (`agarbeslut_183`).
- **Tempot:** 163–168 installerades på 79 sekunder och 169–170 med 2 sekunders mellanrum. Det tyder på ett skript eller en agent, inte på klick i SQL-editorn.
- **Andra källor:** inget orderkvitto, ingen commit och ingen kommentar i #143 nämner installationen. Codex har inte svarat på frågan från 2026-10-28.

Slutsatsen är att installationen gjordes med Tobias konto av en automatiserad session, troligen Codex eller en annan agentsession. Det är inte bevisat. Något uttryckligt ja går inte att hitta.

## Läget nu

- **Självtester i drift** (natten 2026-10-31 02:15, alla gröna):
  - `zeus_selftest_projektfiler` 2/2 (162);
  - `zeus_selftest_styrkontrakt` 8/8 och `zeus_selftest_exekverare` 8/8 (163);
  - `zeus_selftest_moln_filpolicy_165` 1/1;
  - `zeus_selftest_v5_budget_idempotens` 5/5 (167);
  - `zeus_selftest_v5_rattning_170` 2/2.

  Hela natten gav 86/86 gröna.
- **Säkerhetsrapporten** är oförändrad mot baslinjen: 12, 2, 95 och 1. De nio har legat i drift sedan 27/10, och alla kvitton sedan dess (171–183) har mätts med dem på plats.
- **Drift sedan dess:** 171–183 har installerats ovanpå 162–170 med gröna självtester och kvitton.

## Ändring

`STATUS.json` flyttar 162–170 från `ej_i_drift` till `i_drift`, så att filen stämmer med produktionen. 160 och 161 står kvar under `ej_i_drift`. Ingen SQL har körts och ingenting i databasen har ändrats. Driftordningens texter för 160–170 är oförändrade och dokumenterar hur kedjan var tänkt.

## Kvar till Tobias

1. **Avvikelsen från regeln** att drift kräver ditt ja. Den kan inte göras ogjord utan att riva fungerande drift (171–183 bygger på den). Om du godkänner i efterhand är frågan stängd.
2. **160 och 161** förblir oinstallerade. Mitt förslag: 160 behövs inte, eftersom ändringen redan finns, och 161 stryks eftersom Kain är avvecklad. Beslutet är ditt.
3. **Framtida skydd.** Varje `apply_migration` med ditt konto borde lämna ett spår som går att följa. Det kan tas som ett eget förslag.
