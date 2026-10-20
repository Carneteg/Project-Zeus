undefined

### 2026-10-20 — Codex kopplar projektbundna tester till publiceraren

Zeus är koordinatorn; detta är kärnans generella test/publiceringskontrakt, ingen Lokalnyheter-implementation. Staplat på #107 head6ed05c0. Publishern binder katalog och exakt testkommando till DB-slug, tillåter bara flata zeus_tests/<slug>/test_*.py och skannar hela egna testträdet för credentials, storlek och filmoder utan exekvering. Syntetiskt pipelineprov kräver åter full publicering och en enda push efter förlorad ACK. Lokala prov körs; full CI/Docker och Claude-review krävs före merge. Ingen SQL, aktivering, PC-avstängning eller liveleverans. Claude ska granska publisherkopplingen och #103; ändra inte dessa fem cloud-filer parallellt.
