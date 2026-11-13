# K8 local proofs

These tools create disposable **local** PostgreSQL/pg_cron fixtures. They never
use a production connection or copy Zeus data. They explicitly replace inherited
PG connection selectors, use Unix sockets only and check `data_directory`.
Use an empty, user-owned runtime directory. Reports must be outside that runtime.

Prepare the hash-pinned packages listed in
`docs/reviews/k8-job3-2026-11-13/dependencies.json` with the layout documented in
that directory: `postgres/bin`, `postgres/lib/postgresql/pg_cron.so`,
`postgres/share/postgresql/extension/pg_cron*`, and
`packages/usr/lib/postgresql/17/bin/psql`. Compile the pg_cron v1.6.4 source
against the extracted PostgreSQL 17 headers; do not install system-wide.

```sh
python tests/db/k8/probe.py --runtime /absolute/disposable/runtime --output /absolute/new/report-directory
python tests/db/k8/candidate_probe.py --runtime /absolute/disposable/runtime --scratch /absolute/disposable/scratch --output /absolute/new/candidate-report-directory
python -m unittest discover -s tests -p test_k8_probe_cleanup.py
```

`probe.py` uses port 65433, UTC and a synthetic night function. It automatically
runs `parallel_probe.py` during the finite 300-second test; no second terminal is
needed. Allow roughly 12 minutes, including next-minute cron scheduling.
The historical SQL pair is tested unchanged; it is **not** an authorized release.

`candidate_probe.py` uses a separate cluster on port 65434 with scheduled jobs
disabled. It tests the staged install/rollback SQL, its read-only four-case
acceptance test, owner-only ACL (including arbitrary roles, inherited and
dependent grants), idempotence, changed-source refusals and exact restoration.
It also runs install/selftest/rollback with no cron schema, the actual CI
Supabase stubs, and a cron table without alter_job. These produce an explicit
successful skip, never a claim that the night job passed. It does not prove
native Supabase packaging or night acceptance. The cleanup unittest above is
part of existing CI discovery; this database probe is a manual tool.

Cleanup handles partial init (including absent PG_VERSION), startup failures and
unavailable DBs. A failed stop retains potentially live data/socket for diagnosis.
The primary error and secondary cleanup errors are saved separately. Pre-existing
`runtime/data` or `runtime/socket` are refused before setup; no existing cluster is
deleted. Each command returns nonzero on failure or incomplete cleanup.
Historical `probe.py`/`parallel-probe.py` under docs/reviews remain unchanged.
