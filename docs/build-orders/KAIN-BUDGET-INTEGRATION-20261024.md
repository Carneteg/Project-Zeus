# Kain — central budgetbindning (migration 154)

## Problem

Kain-kön i 149–151 var separerad från `agent_tasks`. Därmed kunde ett jobb
claimas utan att Zeus först reserverade belopp i det gemensamma månadstaket.
Terminal rapportering av `cost_sek` var bokföring i efterhand, inte en grind.

## Ändring

- Nya Kain-jobb skapas med `zeus_kain_uppdrag_skapa_v2` och en uttrycklig
  `p_budget_sek`.
- RPC:n skapar ett `agent_tasks`-föräldrauppdrag med `kostnadsvag='direkt'`.
  Den befintliga, serialiserade reservationstriggern från 146 används; ingen
  parallell budgetmotor införs.
- `kain_uppdrag.task_id` binder köjobbet till dashboard, reservation och faktisk
  kostnad. Samma idempotensnyckel ger samma båda ID:n.
- Claim och run kräver en levande central reservation. Historiska obundna rader
  är fortsatt läsbara men kan aldrig claimas.
- Gamla skapar-RPC:n nekar nya jobb fail-closed med hänvisning till v2.
- Stop och terminalresultat speglas till dashboarduppdraget och frigör eller
  avräknar den befintliga reservationen.

## Verifiering före drift

Kör full CI samt `select * from zeus_selftest_kain_budget();` på en isolerad
databasgren. Migration 154 är inte driftbevis förrän den är mergad, applicerad i
produktion och självtestet är grönt där.

## Kvarvarande livegrind

En central reservation begränsar vad Zeus tillåter och redovisar, men den kan
inte ensam stoppa en extern leverantör mitt i ett anrop. Ett betalt Kimi
Claw-jobb får därför inte köras förrän leverantörens Extra Usage/PAYG är
verifierat avstängt eller en extern hård kostnadsgräns är bevisad. Tom claim och
offlineprov är fortsatt kostnadsfria.
