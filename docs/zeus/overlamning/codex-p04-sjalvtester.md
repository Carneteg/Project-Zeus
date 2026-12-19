# P0.4 – egna självtester i 460–464

Codex bygger på `codex/p04-sjalvtester` från `162119cc`. Claude är reserv.
Grenens HEAD är leveransversionen. K1 (#1601) har företräde.

Alla fem nattprov kör egna N/N-kontroller, mutationer och återställning.
Operations Manager behöver knyta nytt drift-ja till SQL och rollback på PR-head.
Tobias mergar driftbeslutet. Tidigare ja stoppar vid ändrade SQL-byte.
Ingen drift eller etikettändring ingår.
