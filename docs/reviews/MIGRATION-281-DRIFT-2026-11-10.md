# Migration 281 i drift — 2026-11-10

Installerad som `20261110173829 / 281_scheduler_fallthrough` i
`zxxxmxrhvhxpvgqebqhb`, från main `3eee9cf6479e6438dd764371a2491d93974bad9c`.

| Kontroll | Utfall |
| --- | --- |
| Giltigt DRIFT_JA | 10 november, ”gör merge och produktionsinstallation”, #699/#701, samt aktuell uttrycklig order att installera efter grön torrkörning |
| Godkänd käll-SHA256 | `6ccd4a80a06b0bf48068e1647a6d28c622d1bd66e6c46510842984afb45a2750` |
| Lagrad körtext md5 | `4f5910b902c1b31a530bd1cabc3d5769`, exakt en statement |
| Körtext SHA256 | `6969c3fb613eca3579151cf129aa209c352d05825ca9f0a644bb910460c18201` |
| Torrkörning/efterprov | 14/14 respektive 14/14, alla namn/rader bevarade, inga felrader |
| Hashbundet prov | `350809d56ee0bfd11750028468486e44f3646b852712d4dad74815b5ab5401ef`, befintliga scheduler_278_281.sql |
| Security-advisors | 20/0/157/1 före/efter, oförändrat |
| Performance/health | 170→170 respektive 0→0, identiska fynd |
| DDL | 1/1 med egen markör, 0 andra |
| Definitioner/ägare/ACL/index | Full katalogparitet med återställningspaketets förväntade efterläge |

Alla 28 rader finns i [maskinkvittot](MIGRATION-281-DRIFT-2026-11-10.json).
De befintliga rollbackproven kör den riktiga schemaläggaren med paketets
transaktionsbundna beroendedubblar och avstängd extern dispatch. De bevisar
inte betald livekörning eller kontroll-/byggsamkörning i M3/M6.
Torrkörningen återställde bevisat efter-280-katalogen. Efterprovet återställde
bevisat den installerade 281-katalogen; inga probehjälpare installerades permanent.

Ändringen ger den befintliga, skyddade byggkön en tur vid en ledig gräns efter
ett kontrolluppdrag. Nödstopp, månadstak, claims, kapacitet och exekverargrindar
består. Ingen aktivering eller ny kö ingår.

Dokumenterad direkt Supabase MCP enligt SAMARBETE.md, med aktuell main och
ärlig markör. Ingen Actions-installation eller ny GitHub-miljökontroll påstås.
Markör: `281 Tobias ja i supabase/migrations/DRIFT_JA.json och aktuell order, Codex direkt Supabase MCP #143, main 3eee9cf6479e6438dd764371a2491d93974bad9c, 2026-11-10`.
Underhållsvakt, lock_timeout=1s och statement_timeout=90s omger körningen.
Molnet är av, budgeten 5 000 kr och inga aktiva arbetare, molnbyggen eller
faktiskt claimade uppdrag fanns före apply och vid slutkontrollen 17:39:55 UTC.
Ingen modellprob, Polymorphic-återstart eller ändring av ägarsvar gjordes.
253:s vakt skapade sitt kända markerade incidentbrus; det bevarades.
Befintliga råd: [RLS utan policy](https://supabase.com/docs/guides/database/database-linter?lint=0008_rls_enabled_no_policy)
och [authenticated SECURITY DEFINER](https://supabase.com/docs/guides/database/database-linter?lint=0029_authenticated_security_definer_function_executable).

Det första verktygsförsökets bekräftelse löpte ut utan testresultat. Ägaren bad
uttryckligen om samma oförändrade torrkörning igen; den gav 14/14 före apply.
Ingen teständring eller alternativ åtkomstväg användes.

Kvitto finns i #143/6774630343 och integreras i befintliga #708 enligt ägarens
förbud mot nya PR:er över taket. Ingen ny Supabase-provgren skapades.
Intern verifiering enligt #681; ingen oberoende ACK påstås.
