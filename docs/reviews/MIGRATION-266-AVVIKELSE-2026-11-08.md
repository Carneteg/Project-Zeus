# Avvikelse: migration 266 installerades utanför workflowet

Fungerar: databasens migrationsrad visar 20261108050442 / 266_incidentverktyg.
Skrivskyddad återläsning ger md5 7e3503b983b665f85481f74b94d180f4 över hela
statements sammanfogade med radbrytning. Det är inte md5 av enbart SQL-filen.

Under utveckling: avvikelsen från driftflödet står kvar som ett öppet ärende,
**84441e55-b54f-493e-a0d5-04a6d5ac46b8**, källa ddl_vakt,
signatur ddl:migration:266, skapat 2026-11-08 05:04:42.570566 UTC.
Ingen ny dubblett skapas och inget ärende stängs av denna bokföring.

## Händelse och underlag

- Operatörens befintliga kvitto i PR #650 redovisar direkt Supabase MCP-apply.
  Det uppger isolerat grenprov, rollback, efterprov, tidigare Claude-granskning
  av kodhead c5f05ff och merge 9568445. Dessa är historiska operatörsuppgifter;
  de är inte nya acceptansprov eller ett nytt godkännande av denna PR.
- Det finns ingen zeus-drift-godkand-körning för 266 att hänvisa till.
- DDL-vaktens öppna ärende redovisar avsaknad av ett gällande drift_migration-ja.
  Dess AI-utredning kunde inte läsa repot. Den osäkerheten får inte beskrivas som ACK.
- Main hade fortfarande 266 i ej_i_drift. Den faktiska installationen bokförs
  som i_drift med explicit avvikelse, inte som om proceduren hade följts.
- DRIFT_JA.json fylls inte på med ett efterhands-ja som skulle se ut att ha
  funnits före installationen. Historiska ägarord och faktiska maskingrindar
  hålls isär.

Nästa steg: Gemini granskar bokföringshead och befintliga belägg; ärendet följs
upp genom normal ärendehantering. Ingen historisk incident körs om eller
räknarnollställs. Alla nya migrationer måste följa Supabase-gren →
rollback-torrkörning → zeus-drift-godkand med faktiskt ja i DRIFT_JA.json.

