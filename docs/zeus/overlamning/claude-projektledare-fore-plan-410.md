# claude-projektledare-fore-plan-410

- Mål: databasdelen av vd-provets fynd (#1243 kommentar 7416468854, #1334, avgränsning i kommentar 7416492763). Effekt i databasen efter drift och anslutning: `zeus_projektledare_start_410` har en rad per anslutet projekt (idébeslut, baslinje, återanvända ja), `zeus_projektledare_hinder_410` har öppna hinder med ägare, nästa försök och klart-kriterium, och `zeus_fasgrind_status` visar produktbeviset (rubriken "Fullt leveranskvitto för varje del på samma release (410)") som rött tills kvittona är fulla.
- Ägare / reserv: claude / codex
- Gren och sha: claude/projektledare-fore-plan @ (se git log), ingen PR (lokalt, inte pushad)
- Gjort: migration 410 (start före första planen, ägargrinden per åtgärdsklass, produktbevis i fasgrinden, hinder), återställning, självtest 5/5, driftlikt prov `tests/db/projektledare_fore_plan_410.sh` (23/23, gröna sviter, återställning, tio mutationer; basen har 408 och 409), `tests/test_migration_410.py`, STATUS (ej i drift), SLUTPROV 410:2, CI.md, legacy_pass_probe, reservation 410. Prövat lokalt med 409 före och efter 410.
- Nästa steg: pusha grenen och öppna PR när samordnaren säger till (ordning efter #1339/409; samma rader i SLUTPROV, CI.md, STATUS och legacy_pass_probe), fristående granskning på exakt head, grön CI (slut-2), Tobias drift-ja med sha256.
- Hinder: anslutningen av Vatten, Elpriskollen och Pant är en datarad i drift (`select zeus_projektledare_start_410(<projekt>)` som driftrollen) och görs inte av migrationen; byggplanen kräver C6 (Tobias läser facit) och strikt G0 före pilot i drift. 390:s slutbevisärende öppnas fortfarande med ansvarig codex (zeus_projektslut_atgard_390, inte ändrat här).
- Senast uppdaterad: 2026-12-04 17:45 CET av claude
- Andel byggorder godkända på första försöket: 19 av 47 (2026-12-04 16:32 UTC)
