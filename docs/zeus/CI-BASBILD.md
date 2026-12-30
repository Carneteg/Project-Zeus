# CI: ögonblicksbild av databaskedjans bas (Z0 steg 2)

**Byggd 2026-12-08 i en annan form än förslaget nedan** (Tobias: "Ja, bygg basbilden"). Basen byggs inte på natten och
läses inte mellan körningar. I varje körning bygger jobbet `databasgrund` ("Databaskedjan, grund") basen en gång från tom
databas (`SELFTEST_DEL=grund`), sparar den som artefakt (`pg_dumpall`, skalets variabler och ett avtryck) och de tretton delarna
återställer den (`SELFTEST_BASBILD`). En del godtar den återställda basen bara om avtrycket (`tests/db/basbild_avtryck.sql`: roller,
katalog, funktionernas källtext, rättigheter, policyer, triggrar, sekvenser och varje tabells rader, md5 per databas) är
lika med den byggda; annars rött. Inte `pg_dump`-text: återställningen skriver om vyers och CHECK-villkors uttryck och
ägarens rättigheter, så samma innehåll gav annan text (lokal prövning 2026-12-08). Varje körning prövar alltså fortfarande hela
historiken från tom databas, och frågan i punkt 4 nedan uppstår inte. Mätt i körning 48028267239 (f870f6f6): grunden 25 minuter, återställningen
cirka 10 sekunder per del i stället för cirka 24 minuter egen bas, alltså cirka 5 × 24 − 25 ≈ 95 fakturerade minuter
mindre per kedja. Proven efter återställningen gick i den körningen långsammare än med egen bas (slut-4 100 minuter
mot 65–78); därför kör delarna `vacuumdb --analyze-only` efter återställningen. Besparingen räknas om efter några
körningar. Grunden räknas mot taket på tre kedjor per PR. Förslaget nedan står kvar som historik.

Ägarbeslut 29/11 ("vi kör på din rekommendation"), punkt 1: basen byggs en gång per natt som ögonblicksbild, och PR:er återställer den och kör bara nya migrationer och självtester. Steg 1 (etiketten `klar-for-merge` och beviset för samma träd, [CI.md](CI.md)) är byggt; det här steget är skjutet till en egen PR, eftersom det ändrar vad kedjan bevisar och inte går att prova utan riktiga körningar.

## Varför

Varje del (`bas`, `slut-1` … `slut-4`) bygger i dag sin egen bas, 14–24 minuter, alltså 70–120 av en full körnings 230–285 fakturerbara minuter (körningarna 46245986900, 46249635915, 46254699146). Med en återställd bas kostar varje del bara sina egna prov.

## Förslag

1. **Nyckel.** `sha256` över innehållet i migrationerna som står i `i_drift` i `supabase/migrations/STATUS.json`, i nummerordning, plus `tests/db/supabase_stubs.sql`, `tests/db/selftest.sh` och Postgres-bildens digest (`postgres:16@sha256:…`, pinnad). Allt annat i nyckeln gör den onödigt kort­livad; allt mindre gör den falsk.
2. **Natten bygger.** Nattkörningen (schedule, alltid hela historiken som i dag) bygger basen från noll, kör hela kedjan, och först när alla delar är gröna sparas `pg_dump --format=custom` av basen med nyckeln ovan (`actions/cache`, sha-pinnad, MIT). Cachen skrivs bara från main, så PR:er kan läsa den men inte förgifta den (GitHubs cache-scope: en PR läser standardgrenens cache, skriver bara sin egen).
3. **PR:en återställer.** Varje del i en PR-körning: hämta cachen med exakt nyckel, `pg_restore`, kör sedan bara migrationerna som inte finns i `i_drift` och delens självtester. Ingen träff (ny migration i drift, ändrade stubbar): bygg från noll som i dag.
4. **Vad som bevisas.** En PR-körning bevisar då "nya migrationer på nattens bas", inte "hela historiken från tom databas". Det är ägarens val (punkt 1); natten fortsätter att köra hela historiken, och en röd natt pausar auto-mergen som i dag.
5. **Prov.** `tests/test_ci_databas_behovs.py` ska låsa nyckelns delar (en migration som läggs till i `i_drift` ändrar nyckeln; en ändring i stubbarna ändrar nyckeln), att cachen bara sparas på `schedule` efter gröna delar, och att en miss bygger från noll.

## Öppna frågor till granskningen

- Delarna `slut-1` … `slut-4` kör sina prov på kastbara kopior av basen; en återställd bas måste ge samma utfall som en nybyggd (till exempel prov som läser oid eller sekvenser). Det behöver provas på en riktig körning innan PR-regeln ändras.
- `actions/cache` är en ny action i `kontrakt.yml`, och `merge_vakt` klassar cache som C. Ägaren mergar.
- Storlek: dumpen ska mätas (gränsen är 10 GB per repo; äldre poster rensas automatiskt efter 7 dagar utan läsning).
