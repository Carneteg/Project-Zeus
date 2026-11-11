# SQL271: stopp före installation — 2026-11-11

#673 mergad som `5bbf41b9554738a904f7a55d706a69f58c037eac`, efter alla gröna
obligatoriska kontroller och kvalitet på sluthead
`c50b9d7fb4ef7fd7da66a4a867a5b2846e308607`. Alla 17 gamla reviewtrådar lösta.
Tobias uttryckliga merge-/driftorder är registrerad i DRIFT_JA.json och
[#143/6790443914](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-6790443914).
Oförändrad godkänd SQL-SHA256:
`ca6239c1177d6e532d0dad6f309e64eb57d664e5b5806069b29894ebc685472e`.

**271 är inte installerad. Ingen apply_migration anropades i produktion.**
Ingen teständring eller försvagning gjordes. Sekvensräknare ingår inte i
kontrollen av återställda tabellrader.

## Faktisk blockerande rad

`zeus_selftest_byggorder_budget_229`: **25/26**.

- Test: **280: budgetbrist stoppas öppet och eget val respekterar modellens månadstak**.
- Ok: **false**.
- Detalj: **280: monthly model cap was bypassed by own choice**.

Testet kommer från 280, rader 2340–2376. Det sätter modellens månadstak till 1,
och kräver att både zeus_modell_inom_tak och zeus_byggorder_egen_modell
nekar det egna valet. Den sammansatta OR-kontrollen berättar inte vilken
av delarna som föll. Rotorsaken är inte fastställd. 271 lämnar 229:s
funktionskropp oförändrad; faktisk prosrc-md5 i drift
`7b2e648659def1561ee6eb04762298e5`. Inget produktions-A/B-jämförelseprov kördes.

## Torrkörning och återställning

Den dokumenterade direkta Supabase-vägen enligt SAMARBETE.md användes,
som för 277; ingen Actions-installation eller ny automation påstås.
Molnet pausat, inga aktiva verkliga arbetare, molnbyggen eller claimade
uppdrag. Budget 5000 och nödstopp false oförändrade. 90 s statement_timeout,
1 s lock_timeout, underhållslås och egen sanningsenlig driftmarkör.

Första samlade anropet avbröts vid 90 s i befintlig 227 och rullades tillbaka.
Därefter separata HELA sviter med samma 90 s-gräns och samma assertions:

| Svit | Godkända/resultatrader |
|---|---|
| installningar |19/19|
| nyckelkontroll |3/3|
| nyckelsidan |2/2|
| nycklar |9/9|
| nyckel_till_arbetsyta_248 |17/17|
| utforska_226 |36/36|
| trappan_227 |23/23|
| byggorder_budget_229 |25/26 — STOPP|
| larande_kontroll, larande, incidenter_261 |inte körda efter stoppet; 33 fall|

135 unika resultatrader från de separata sviterna är sparade, 134 gröna / 1 röd.
Det tidigare nativeprovets 168/168 är separat bevis och ersätter inte detta
produktionsutfall.

227 gav först 23/23 men full tabellparitet föll även efter yttre rollback
under ReadCommitted. Den ursprungliga avvikelsen är bevarad. Ett diagnostiskt
omprov med RepeatableRead gav 23/23 och full katalog-/radparitet, med samma
90 s-gräns. Det ger en sammanhängande snapshot trots samtidiga cron-commits;
inga tabeller eller testvillkor undantogs. 229 kördes också i RepeatableRead.
Efter den röda raden är hela public-funktionskatalogen och samtliga public/
vault-bastabellernas radfingeravtryck identiska inom provets snapshot.
Ledger och de åtta verkliga föredefinitionerna är därefter återlästa: 271
saknas, alla åtta body-md5 matchar det förberedda före-/återställningspaketet.
Inga andra cronjobb eller produktionsinställningar pausades/ändrades.

Advisors före/efter identiska faktiska fynd (bara observationstid bortses):
security 20/0/157/1, performance 158 oindexerade FK  + 11 unused_index  + 1
anslutningsanmärkning, health 0. Ingen ny Supabase-provgren skapades här;
båda tidigare grenar är borttagna. Det korta automatiska granskningsstoppet
som hänvisade till äldre QA-mandat löstes genom kontroll av det senare
uttryckliga produktionsmandatet, i samma verktyg; inget kringgående gjordes.

[Råa självtestrader, fel, rollbackavvikelser och kontrollutfall](MIGRATION-271-STOPP-2026-11-11.json).

Codex äger kvarvarande installation. Den röda 280-raden måste klarläggas innan
271 kan installeras. Tobias DRIFT_JA för oförändrad 271 gäller; ett nytt ja
för samma bytes efterfrågas inte. En eventuell ändrad migrationsfil kräver
nytt hashbundet beslut efter konkret rättning/prov.
