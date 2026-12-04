# G0-prov av ägarens två beslutsvägar

Codex bygger på `codex/g0-agarbeslut-db-prov` från `40c3baa4`. Claude är reserv.
Databasdel 4 kör provet i samma kastbara databas som G0-prov 388.
En expert misslyckas och Domaren säger STOPPA i båda fallen.
När Styrelsen misslyckas sparar ägaren först en motiverad ersättningsversion.
När Styrelsen har lämnat STOPPA godkänner ägaren dess frysta version direkt.
Provet kontrollerar att det separata godkännandet ger projekt och mandat på den versionen,
med ägarens budget, tillåtna handlingar och kriterier. Transaktionen rullas tillbaka.

Båda fallen passerade lokalt i nätlös PostgreSQL 16. Nästa steg är fristående granskning och GitHub CI.
[Samordning i #143](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-7338304160) · [Klientproven i #1270](https://github.com/Carneteg/Project-Zeus/pull/1270#issuecomment-7338311023).
