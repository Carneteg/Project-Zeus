# claude-k9-fix-20261129

- Mål: rätta PR #1154 (K9, #1153) efter fristående granskning GODKÄNN EFTER RÄTTNING.
- Ägare: claude. Gren `claude/k9-fix` från `origin/cursor/k9-bestall-funktion-366e` (b0ea2149). Inte pushad.
- Gjort:
  1. Inställningssökningen (#1149, `fkInstFiltrera`) visar matchande funktionsbeställningar i `#fkBestTraffar` med länk till raden i Beslut (`data-fb-ga`, fokus på `[data-fb-rad]` efter ruttens fokus). Inställningsvyn läser `zeus_funktion_bestallning` parallellt. Beslut har inte längre en egen sökning, och korten bär inget `data-inst`.
  2. "Saknas i drift" visas bara för PGRST202, PGRST205, 42P01 och 42883. Andra läsfel ger "Beställningarna kunde inte läsas.", och andra skrivfel "Beställningen kunde inte skickas." (`zeus_spärr:` visar fortfarande databasens orsakstext). `lasVy` bär nu felkoden (`e.code`).
  3. Efter ett nätfel eller ett svar utanför kontraktet läses listan om med `fbLas()`. Utkastet töms fortfarande, så att ingen beställning skickas två gånger.
- Prov: `sites-admin/test-v3-funktion-bestall.cjs` (varje rättning har ett eget prov som faller utan rättningen) och `tests/test_forenklad_brygga.py` (resa: sök → länk → raden i Beslut).
- Nästa steg: fristående granskning på exakt head, sedan push från huvudsessionen.
- Senast uppdaterad: 2026-11-29 av claude
