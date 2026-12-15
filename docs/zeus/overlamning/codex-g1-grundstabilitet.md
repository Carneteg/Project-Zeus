# codex-g1-grundstabilitet

Codex bygger G1 från main 7066a9b9 på `codex/g1-grundstabilitet`. Claude är reserv.
Migration 472, worker, Växelns flaggtext och prov. Isolerad PostgreSQL och Python.
163 satte exekverarens ägarvärde, standard och max till ett omförsök. Inget tak ändras.
Nästa steg är oberoende granskning och CI. Klass C, Tobias mergar. Ingen drift utan separat sha256-bundet ja.

OM:s tillägg 15/12 för #1608 ingår i 472. Dödade projekt får inaktiv 390-rad utan nästa tid.
434 hoppar över dem. Tidigare episoder och beslut behålls. Paus hanteras som förut.
X7 kör tests/db/projektavslut_472.sql för både befintliga och nya stängningar, aktiv kontroll och paus.
Rollback återinför NOT NULL utan att starta om dödade projekt.
