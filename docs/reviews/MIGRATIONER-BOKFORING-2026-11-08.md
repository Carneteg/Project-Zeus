# Fem migrationslarm: provisorisk avstämning med DDL-spår

Veckouppdrag punkt 5. Skrivskyddat läst ur `supabase_migrations.schema_migrations`, `zeus_ddl_logg` och senaste nattlogg den 8 november. Inga SQL-definitioner, nycklar, historikrader eller budgetvärden ändrades av inventeringen.

| Nummer | Migrationsrad | Markerade DDL-händelser 6 november UTC | Aktuellt objekt / nattprov | Slutsats och åtgärd |
|---|---|---|---|---|
| 228 | Saknas | 38, kl. 12:56:41, markör börjar `228 Tobias ja` | Datakategori-/modellfunktioner; 9/9 | Provisorisk, ej klassificerad. 11 kroppar från228, fyra från241; aktuell metadata och explicit ACL belagda. Fyra dynamiska kroppars helparitet, historisk SQL/data/ACL återstår. Se228-underlaget. Bevara senare policy. |
| 229 | Saknas | 34, kl. 11:59:42, markör börjar `229 Tobias ja` | Budget-/förbedömningsfunktioner; 23/26 | Provisorisk, ej klassificerad. 19 kroppar matchar229, tio senare230/243/250/252/261; explicit ACL och objektmetadata belagda. Original-SQL, historiska budgetdata och ärvda ACL återstår. Se229-underlaget nedan. Kör inte om budgetpolicyn. |
| 230 | Saknas | 37, kl. 12:32:53, markör börjar `230 Tobias ja` | `zeus_byggplan_ar_klar`, `zeus_byggplan_markera_klar`, fas-/planobjekt; 9/9 historiskt | Provisorisk, ej klassificerad. 20 kroppar matchar230 och fyra senare237/261/262; aktuella ACL/objekt belagda. Original-SQL, historiska plan-/fasdata, vy-/ändringskedja och ärvda ACL återstår. Se230-underlaget nedan. |
| 241 | Saknas | 7, kl. 13:00:41, markör börjar `241 Tobias ja` | `zeus_modell_anropbar_cell`, `zeus_modell_valbar_cell`; 7/7 | Provisorisk, ej klassificerad. DDL-spår och senare komponentjämförelse belagda; full original-SQL, historiska DML-effekter, beroendekedja och ärvda ACL återstår. Se241-underlaget nedan. |
| 245 | Saknas | 13, kl. 16:34:12, markör börjar `245 Tobias ja` | `zeus_forsok_tak`, `zeus_forsok_tak_golv`; 11/11 | Provisorisk, ej klassificerad. Nio kroppar från245, fyra från252/253/261; explicit ACL belagd. Original-SQL, full senare kedja/data/ärvd ACL återstår. Se245-underlaget. Inga tak eller loopgrindar ändras. |

DDL-vakten markerar samtliga fem grupper `utanfor_flodet=true`. Beviset visar körda DDL-kommandon med objektnamn och markör, inte en lyckad installation av varje rad i originalfilen. Samtliga fem är därför **provisoriska och ej klassificerade**: avsaknad av migrationsrad är ett observerat faktum, men orsaken och full filparitet är inte bevisade. Tidigare formuleringar om bekräftade bokföringsluckor var för starka och rättas här. Inget migrationsnummer läggs till påhittat i databasen, inget larm nollställs och ingen historisk fil körs om blint. 266 är en separat installerad rad med avvikelse, inte en av dessa fem.

Funktionsfingeravtryck avlästa med `md5(pg_get_functiondef(...))`:

| Funktion | md5 |
|---|---|
| `zeus_selftest_personuppgifter_228` | `9ace56bf6f608975ce04937c99281320` |
| `zeus_selftest_byggorder_budget_229` | `22c468f3c6a9a851d9e7fbeccc5846b4` |
| `zeus_selftest_nasta_steg_230` | `ad6a337ddf1c97350cbd023868237d2c` |
| `zeus_selftest_utan_sparr_241` | `7305b161693e79ac91ca94b8fd9b037f` |
| `zeus_selftest_korningstak_245` | `7ab3f8ca02532f1f144256f1981d45b8` |

Dessa hashvärden identifierar observerade funktioner, inte originalfilernas checksummor. Ingen ny självtestkörning eller full historisk SQL-paritet påstås.

## Senare komponentavstämning av241, 2026-11-09

[Separat skrivskyddat underlag](MIGRATION-241-KOMPONENTPARITET-2026-11-09.md) jämför
alla sex funktionskroppar med originalfilen, deklarationer/revoke-villkor och vissa datapostvillkor.
Sex kroppar är byte-identiska och de avlästa eftervillkoren stämmer. Det bevisar inte
att alla DML-satser kördes tillsammans, att ärvda ACL var identiska historiskt eller
att hela originalfilen installerades. Ingen lagrad migrations-SQL med241:s unika
hjälpfunktionsnamn hittades. Klassningen för241 förblir därför provisorisk.

Detta är läsinventering; ingen funktion eller självtest kördes, inget historiespår
ändrades och ingen äldre migration återinstallerades. Äldre hash-tabell ovan avser
`pg_get_functiondef`; det nya underlaget märker uttryckligen sina andra hashmått.

## Senare komponentavstämning av230, 2026-11-09

[Separat skrivskyddat underlag](MIGRATION-230-KOMPONENTPARITET-2026-11-09.md):
20 av24 funktionskroppar matchar original230; fyra matchar senare237/261/262
med MD5, SHA256 och byteantal. Deklarationerna matchar dessa källor. Aktuella
rättigheter, tre vyers metadata, triggers, check-villkor och cron-konfiguration
har lästs. Det är inget nytt självtest- eller körningskvitto. Originalets
återfyllning av planer, hela vy-/ACL-kedjan och lagrad installations-SQL är
inte verifierade.230 förblir provisorisk; inga planer startas och inget larm stängs.

## Senare komponentavstämning av229, 2026-11-09

[Separat skrivskyddat underlag](MIGRATION-229-KOMPONENTPARITET-2026-11-09.md):
alla29 kroppar identifierade,19 från229 och tio från senare230/243/250/252/261.
MD5/SHA256/byteantal och angivna deklarationsegenskaper matchar.116 uttryckliga
REVOKE-/GRANT-rollvillkor stämmer; två inställningsmetadata, trigger och check
lästa.34 DDL-spår men ingen lagrad original-SQL.201:s dynamiska testomskrivning,
historiska budgetdata och full ACL-/ändringskedja är inte styrkta.229 förblir
provisorisk. Inget självtest, budgetbeslut eller återstart kördes i drift.

## Senare komponentavstämningar av228 och245, 2026-11-09

[228-underlaget](MIGRATION-228-KOMPONENTPARITET-2026-11-09.md) identifierar15
uttryckliga kroppar:11 från228 och fyra från241. Fyra DO-omskrivna funktioner
har separat markör-/fingeravtrycksläsning, inte helkropps-/historikparitet.
67 explicita ACL-rollvillkor samt aktuella kolumn-/trigger-/checkmetadata stämmer
med angiven källa; workspace-checken är borttagen i linje med241.

[245-underlaget](MIGRATION-245-KOMPONENTPARITET-2026-11-09.md) identifierar13
kroppar: nio från245 och fyra från252/253/261.52 explicita ACL-rollvillkor
stämmer.253:s omslutna245-självtest har en separat26150-byte-kropp som matchar252.
38 respektive13 DDL-spår återlästa; lagrad original-SQL saknas för båda.
Full historisk data-/installations-/ACL-kedja är inte styrkt. Båda förblir
provisoriska; inga tak, policyer, uppdrag eller självtester körs/ändras i drift.
