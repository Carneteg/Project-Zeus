# kodhandelser-20261125

- Mål: fliken Händelser i koden i Kommandobryggan v3, med en rad per PR-händelse och push i `zeus_kodhandelse` (migration 361) och larmen enligt kanon 2026-11-25; effekten går att läsa i `zeus_kodhandelser` efter drift.
- Ägare / reserv: claude / codex
- Gren och sha: claude/kodhandelser @ se `git log -1 origin/claude/kodhandelser`, ingen PR än
- Gjort: migration 361 med återställning, självtest 8/8 och `tests/db/kodhandelser_361.sh` (29 mutationer); `scripts/kodhandelser.py` och workflowen `zeus-kodhandelser.yml`/`zeus-kodhandelser-push.yml`; fliken (`62-kodhandelser.js`, `test-v3-kodhandelser.cjs`), kontrakten och reservationen.
- Nästa steg: öppna PR:en, fristående Claude-underagent granskar exakt head, grön CI; Tobias mergar (C-listan) och ger drift-ja för 361 bundet till sha256 i STATUS.json; Claude driftsätter via zeus-drift-godkand.
- Hinder: Tobias merge och drift-ja (DRIFT_JA-posten för 361 är inte införd i rättningsrundan).
- Uppföljning (granskningen av #1065 på cf6e4e68, en senare migration; 361:s SQL ändras inte):
  - L1: en push till en PR-gren ger två larm (pushad och uppdaterad); larma `uppdaterad` bara utan `pushad` med samma gren och head_sha.
  - L2: reservens undantag gäller också en helt ny gren utan push från grenens part; kräv minst en tidigare push.
  - L3: samtidiga registreringar kan missa massstängningen; advisory lock per repo i registreringen.
  - L5: grenar skapade före merge saknar push-workflowet och loggar bara `uppdaterad`; går över av sig själv.
  - L6: aktor_part tas ur sådant som kan förfalskas (släprader) eller saknas (ägarens konto utan app); visas som okänd part.
  - L7: återställningen prövar inte märkningen `361:` på vyer och funktioner (ofarligt; migrationen nekar främmande objekt).
  - Uppdragsraden läses från main och, när main saknar den, från grenens head (bara med grenens prefixpart som byggare).
- Senast uppdaterad: 2026-11-25 av claude
