# Fem migrationslarm: bokföringsluckor med DDL-spår

Veckouppdrag punkt 5. Skrivskyddat läst ur `supabase_migrations.schema_migrations`, `zeus_ddl_logg` och senaste nattlogg den 8 november. Inga SQL-definitioner, nycklar, historikrader eller budgetvärden ändrades av inventeringen.

| Nummer | Migrationsrad | Markerade DDL-händelser 6 november UTC | Aktuellt objekt / nattprov | Slutsats och åtgärd |
|---|---|---|---|---|
| 228 | Saknas | 38, kl. 12:56:41, markör börjar `228 Tobias ja` | Datakategori-/modellfunktioner; 9/9 | Bekräftad historiklucka; DDL kördes. Full filparitet ännu inte bevisad. Bevara senare 241-policy och stäm av objekt/data/ACL innan historiesanering. |
| 229 | Saknas | 34, kl. 11:59:42, markör börjar `229 Tobias ja` | Budget-/förbedömningsfunktioner; 23/26 | Bekräftad historiklucka och röd testfixtur. Rätta testerna och jämför senare 252/261-definitioner; kör inte om budgetpolicyn. |
| 230 | Saknas | 37, kl. 12:32:53, markör börjar `230 Tobias ja` | `zeus_byggplan_ar_klar`, `zeus_byggplan_markera_klar`, fas-/planobjekt; 9/9 | Används i drift. Historiklucka kvar; spåra full fil utan att starta planer. |
| 241 | Saknas | 7, kl. 13:00:41, markör börjar `241 Tobias ja` | `zeus_modell_anropbar_cell`, `zeus_modell_valbar_cell`; 7/7 | DDL bevisad; historiklucka. Stäm av dagens klassfilter och senare definitioner; ingen äldre säkerhetspolicy återinstalleras. |
| 245 | Saknas | 13, kl. 16:34:12, markör börjar `245 Tobias ja` | `zeus_forsok_tak`, `zeus_forsok_tak_golv`; 11/11 | DDL bevisad; historiklucka. Kontrollera den senare kedjan 249/251/252; inga tak eller loopgrindar ändras. |

DDL-vakten markerar samtliga fem grupper `utanfor_flodet=true`. Beviset visar körda DDL-kommandon med objektnamn och markör, inte en lyckad installation av varje rad i originalfilen. Därför klassas de som bokföringsluckor med kvarstående proveniens-/paritetskontroll. Inget migrationsnummer läggs till påhittat i databasen, inget larm nollställs och ingen historisk fil körs om blint. 266 är en separat installerad rad med avvikelse, inte en av dessa fem.

Funktionsfingeravtryck avlästa med `md5(pg_get_functiondef(...))`:

| Funktion | md5 |
|---|---|
| `zeus_selftest_personuppgifter_228` | `9ace56bf6f608975ce04937c99281320` |
| `zeus_selftest_byggorder_budget_229` | `22c468f3c6a9a851d9e7fbeccc5846b4` |
| `zeus_selftest_nasta_steg_230` | `ad6a337ddf1c97350cbd023868237d2c` |
| `zeus_selftest_utan_sparr_241` | `7305b161693e79ac91ca94b8fd9b037f` |
| `zeus_selftest_korningstak_245` | `7ab3f8ca02532f1f144256f1981d45b8` |

Dessa hashvärden identifierar observerade funktioner, inte originalfilernas checksummor. Ingen ny självtestkörning eller full historisk SQL-paritet påstås.
