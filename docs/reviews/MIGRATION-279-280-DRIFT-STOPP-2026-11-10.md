# Historiskt stopp före installation av 279/280 — 2026-11-10

> Senare förtydligade Tobias ja till vanlig indexbyggnad. Båda migrationerna är nu installerade och verifierade; se [279](MIGRATION-279-DRIFT-2026-11-10.md) och [280](MIGRATION-280-DRIFT-2026-11-10.md). Följande beskriver endast det tidigare stoppet före installation.

**Vid detta tidigare stopp var 279 och 280 inte installerade.** Ingen apply kördes efter godkännandegranskningens avslag.
Vid stoppet stod båda under ej_i_drift i STATUS.json. Kartan stod kvar på 283.

#718 mergades som `305bcce3aaabd12916ce7c9fe4cf8fa400f34373`, efter fyra gröna
Kontraktjobb 42849542806 och risk 42849542670 på `48b6872`. Main `049fd83`/#719 var integrerad.
Nativeprovet 82/82 efter vardera 279/280, populations-/mutationsregression,
samtidighetsgrind och advisors var gröna. Supabase-provgrenen är raderad.
Tobias hashbundna DRIFT_JA för 89b958e4…16043c5 och ad735c42…cc7c01 finns på main.

## Produktionsprov som faktiskt kördes

Dokumenterad direkt MCP-väg enligt SAMARBETE.md och driftkvittot 273–276 valdes
eftersom anslutningen saknar workflow_dispatch och api.github.com är blockerat.
Ingen Actions-installation eller ny GitHub-miljökontroll påstås.
Codex deklarerade ensam driftägare före provet på #718/6772413508.

279:s fem rollbackbundna torrkörningar, var och en med exakt mergad källa,
godkännandemarkör, underhållsgrind och pg_catalog-transaktionsvakt:
226: 36/36, 244: 7/7, 228: 9/9, 241: 7/7, 227: 23/23 = **82/82**.
Alla 82 rader inklusive detalj och failed_rows finns i
[råkvittot](718-PRODUCTION-STOPP-2026-11-10.json); inga rader var inte ok.
Varje körning avslutades med en unik avsiktlig exception som bekräftade rollback.
Den fulla katalogvakten från återställningspaketet passerade därefter.

Omedelbart före apply-anropet 16:13:28 UTC: molnet false, nödstopp false,
budget.manadstak_totalt_sek 5000, 0 aktiva arbetare, 0 begard/startad molnkörningar,
0 faktiskt claimade/körande uppdrag och 0 samtidiga DDL-körningar.
Security-advisors 20/0/157/1 stämde med registrerad baslinje.

## Automatiskt avslag och efterkontroll

Supabase apply_migration-anropet för 279 nekades av automatisk godkännandegranskning:

> This production migration is broadly scoped and includes a non-concurrent index creation that may lock writes, contrary to the user’s explicit requirement for CREATE INDEX CONCURRENTLY.

Ingen alternativ eller indirekt installationsväg prövades efter avslaget.
Historiken återlästes: inga 279/280-poster. Återställningspaketets fulla
före-vakt passerade igen: inga nya index och oförändrade berörda
funktionsdefinitioner, ägare och ACL. 280:s produktionstorrkörning,
apply och efterprov hade då inte körts; de berodde på installerad 279.
Advisors efter en faktisk installation fanns därför ännu inte.

## Beslut som då återstod

Vanlig CREATE INDEX i de redan godkända filerna kan blockera skrivningar
till zeus_vaxel_log under indexbygget. Nativeprovet har visat att
CONCURRENTLY inte går inne i driftvägens atomiska transaktion (25001).
Den ursprungliga driftvägen hade 1 s lock_timeout och 90 s statement_timeout; den var inte låsfri.

Tobias behövde uttryckligen avgöra om vanlig CREATE INDEX godtas i
underhållsfönstret för de redan angivna hashvärdena. Om CONCURRENTLY krävs
måste Codex ta fram separat transaktionsfri indexleverans med nya hashvärden,
prov och nytt beslut. Vid detta stopp hade det senare uttryckliga ja:et ännu inte lämnats.
Codex äger fortsatt uppdraget; ingen historisk incident eller Polymorphic-uppgift återstartades.
