# kodhandelser-20261125

- Mål: fliken Händelser i koden i Kommandobryggan v3, med en rad per PR-händelse och push i `zeus_kodhandelse` (migration 361) och larmen enligt kanon 2026-11-25; effekten går att läsa i `zeus_kodhandelser` efter drift.
- Ägare / reserv: claude / codex
- Gren och sha: claude/kodhandelser @ se `git log -1 origin/claude/kodhandelser`, ingen PR än
- Gjort: migration 361 med återställning, självtest 8/8 och `tests/db/kodhandelser_361.sh` (29 mutationer); `scripts/kodhandelser.py` och workflowen `zeus-kodhandelser.yml`/`zeus-kodhandelser-push.yml`; fliken (`62-kodhandelser.js`, `test-v3-kodhandelser.cjs`), kontrakten och reservationen.
- Nästa steg: öppna PR:en, fristående Claude-underagent granskar exakt head, grön CI; Tobias mergar (C-listan) och ger drift-ja för 361 bundet till sha256 i STATUS.json; Claude driftsätter via zeus-drift-godkand.
- Hinder: Tobias merge och drift-ja.
- Senast uppdaterad: 2026-11-25 av claude
