# Isolera rökprovet i leveranssvepet

Codex arbetar på codex/sandlada-475 från 3a223818. Claude är reserv.
När 475 försöker eskalera ett ärende i sandlådan dämpar 343 frågan.
269 får då inget ägarkort och kastar ett undantag som rullar tillbaka svepet.
489 undantar bara sandlådans kortsteg. Dess öppna ärenden behåller ansvarig och tidsgräns.
Provat med lokala PostgreSQL 16 och X7:s migrationsordning. Testet körs utanför självtestramen.
Före rättning rullades sex ärenden tillbaka. Efteråt väntade fyra unika ägarkort och två
sandlådeärenden stod kvar. Upprepning, rättigheter och återställning kontrollerades.
Nästa steg är fristående granskning, CI och separat godkännande av drift.
Verifiera sedan varje förfallet ordinarie ärende mot dess kort eller tidigare beslut.
Följ sandlådans öppna ärenden separat. Inget ärende är löst av själva undantaget.
