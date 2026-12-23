# claude-publik-logg-20261223

- Mål: byggplaner, belopp och modelltext syns inte i de publika loggarna för zeus-cloud-run. Innehållet finns som förut i agent_tasks och agent_events.
- Ägare / reserv: claude / codex
- Gren och sha: claude/project-thread-e7d3w9, se PR:en
- Gjort: utskrifterna visar uppdragets styrtaggar, verktygets namn, utfall och textlängd. Fel visas med typ och kod. Prov i tests/test_publik_logg.py.
- Nästa steg: när #1735 och #1740 är mergade, ta in main. `_goal_for_stdout` krockar med #1735: behåll den här grenens version och rätta förväntan i tests/test_plankostnad.py. Därefter ny granskning, CI och merge.
- Hinder: #1735 och #1740 ska in först.
- Senast uppdaterad: 2026-12-23 07:00 CET av claude
