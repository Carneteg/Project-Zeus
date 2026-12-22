# K1: projektets egna länkar

Gren `claude/project-thread-w0tf4p`. Ligger på main efter #1729 och #1730.

- Betallänk: bara exakt den adress på `buy.stripe.com` som finns sparad för projektet i `zeus_projekt_erbjudanden`.
- Datakälla: bara exakt adress i `KALLANKAR` (kod i detta repo), och bara när källans namn står i `datakallor.json`.
- Projektslutet läser samma sparade betallänkar som byggkedjan.
- Prövat mot Elpriskollens publika sida och repo: 'extern länk' försvinner. Kvar är 'strategi data', som är ägarens lista.

Nästa steg: fristående granskning på exakt head, grön CI och merge.
