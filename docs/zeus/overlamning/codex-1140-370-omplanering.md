# Överlämning: #1140 / migration 370

- Mål: tekniska omplaneringsfel får budgeterat omförsök; stoppat eller aktivt oberoende syskon fryser inte planen.
- Gren: `codex/1140-370-omplanering`
- Bas: `935ed200c786a9e1ba079d21802383b8d2ed59b9`
- Gjort: kort design i #1140; migration och statiska kontraktsprov byggda.
- Nästa: PG16 med produktionens baslinjetrigger, fristående granskning, CI, drift-ja med sha256.
- Hinder: 368 finns inte i mains reservationsfil men är uttryckligen Claudes; 369 är #1133 och fryst. Därför används 370 enligt ägarens order.
