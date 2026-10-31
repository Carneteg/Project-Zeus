# Strukna migrationer

Filerna här installeras aldrig. `tests/db/selftest.sh` och kontraktstesterna läser bara `supabase/migrations/NNN_*.sql`.

- **160_zeus_dialog_tva_forsok.sql:** dialogändringen finns redan i drift under 159; 160 skulle bara ha gett den en egen post.
- **161_kimi_swarm_v1.sql:** Kimi Swarm v1 byggde på Kain, som migration 169 pensionerade 2026-10-27.

Tobias beslutade 2026-10-31: "stryk 160 och 161". Avstämningen av 162–170 står i `docs/reviews/MIGRATION-162-170-AVSTAMNING-20261031.md`.
