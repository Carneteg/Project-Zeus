# 459. Skilj interna kontroller från okänd trafik och leveranser

Codex ansvarar med Claude som reserv. Gren codex/rapport-459-20261214, byggd på 357e362c. Exakt version anges i PR.

Avgränsning och berörda filer står i uppdragsraden. Nästa steg är oberoende granskning, ordinarie kontroller och ny kontroll mot aktuell main före integration. Behåll utkastet utan egen merge. Inga aktiveringar, betalningsprov eller driftbeslut. Återställ genom att lämna grenen utanför integration. En driftsatt migration kräver eget återställningsbeslut.

14 december 2026, Codex.

19 december: 459 är struken och ersätts av 487. PR:en är nu fristående från förslagsändringen i #1584 och jämförs mot main. Källorna i rapporten sorteras deterministiskt och Python läser uttryckligen UTF-8. pg_temp står uttryckligen sist i den nya funktionens sökväg; att ta bort det skulle göra temporära relationer först igen. PostgreSQL 16:s CREATE FUNCTION-dokumentation verifierar detta. Originalets sökväg återställs exakt vid rollback. 254 lokala unit-/kontraktsprov, varav ett PR-kontextberoende överhoppat; övriga gröna. Det syntetiska databasprovet ingår nu uttryckligen i obligatorisk CI (slut-2), men PG16 saknas lokalt. Ingen drift eller betalningsåtgärd.
