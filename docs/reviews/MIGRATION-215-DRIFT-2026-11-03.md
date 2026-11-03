# Migration 215 i drift (2026-11-03)

Tobias skrev i chatten 2026-11-03 "ja merga 456 och kör 215" och, efter rättningen av självtestet i #458, "kör 215". #456 mergades som `097a88d` och #458 som `727ddeb`.

## Vad 215 gör
- **`zeus_projekt_pausa_checkpoint`** (från 210) godtar nu också Zeus egen cell, alltså raden i `zeus_projekt_infra` med `sjalv` och repot exakt `Carneteg/Project-Zeus`. Cellen saknar mandat och kunde därför inte pausas tidigare. Signaturen och rättigheterna är desamma, och i övrigt är funktionen oförändrad.
- **Knappen "Ja, och stanna efter denna del"** i Kommandobryggans beslutskö pausar först och svarar sedan ja. Det gäller både självbygget och projektbyggen.
- **Självtestet** `zeus_selftest_stanna_efter_del` har 4 punkter.
- Inga tabeller, villkor eller data har ändrats.

## Driftflödet
1. **Filen:** origin/main `727ddeb`. md5 är `865a9c32…` med sista radbrytningen och `15de50f1a6a7171867f15991d683bd6d` utan den.
2. **Första torrkörningen** gjordes på `097a88d`, före #458. Självtestets punkt (b) blev röd.
   - Kontrollen att ingen del 2 skapats hittade Zeus cells riktiga Del 2 (plan 60b6331d, godkänd).
   - Beteendet var rätt: `nasta_order` var null, och del 1 blev godkänd med verifierad sha.
   - Inget sparades. Rättningen i #458 begränsar kontrollen till självtestets egen plan.
3. **Andra torrkörningen**, på den nya texten: md5 kontrollerades först, sedan kördes filtexten och självtesterna. Resultat: `TORRKORNING_OK` med stanna_efter_del 4/4 och inga fel i styrkontroller eller sjalvbygge. Allt rullades tillbaka.
4. **Körning:** `apply_migration` med namnet `215_stanna_efter_del` lyckades. Version **20261103173739**.
5. **md5 i `supabase_migrations`:** `15de50f1…`, identisk med filen utan sista radbrytningen.
6. **Självtester i drift:**
   - `zeus_selftest_stanna_efter_del` 4/4
   - `zeus_selftest_styrkontroller` 9/9
   - `zeus_selftest_sjalvbygge` utan fel
7. **Zeus cell efter självtestet:** fortfarande `pausad` (fas Pausat) och 3 ordrar, alltså oförändrad.
8. **Advisors:** 13/0/131/1, oförändrat mot baslinjen.

## Kvar
- Zeus cell är pausad och `sjalvbygge.pa` är av. När cellen återaktiveras ska fasen sättas till till exempel Bygge, eftersom 210 nekar pausen i fasen Pausat.
