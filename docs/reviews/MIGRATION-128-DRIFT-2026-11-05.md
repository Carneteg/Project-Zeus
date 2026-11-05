# Migration 128 i drift (2026-11-05)

Tobias sa ja i chatten 2026-11-05.

**Ja-underlaget:** Claude föreslog en lista, och Tobias svarade ”ja på allt”. I listan stod 128 för sig, som nummer två efter 126 och före 132, och varje migration skulle köras en i taget med driftflödet. Tobias klickade också Ja på driftfrågan i beslutskön (`444572e6`) kl. 14:59 UTC.

Texten innehåller ordet `delete`, i triggern `zeus_ide_tak_guard` (`before insert or update or delete on zeus_ide_tak`), och då ställer Supabase-kopplingen en säkerhetsfråga. Därför kördes migrationen först när Tobias hade skrivit ”vid datorn”. Frågan i beslutskön är verkställd.

**Vad 128 gör:** den sätter ett kostnadstak per idé och rond.
- Analysen av en idé (rådets skills, Domaren, The board och omförsök) stoppas i växeln när ronden har kostat taket.
- Standardtaket är 25 kr. Ägaren kan sätta ett eget tak på idékortet med `zeus_ide_satt_tak`.
- En ny rond börjar om från noll.
- Inga data tas bort eller skrivs över.

## Versionskedja

| Bevis | Värde |
|---|---|
| Fil | `supabase/migrations/128_tak_per_ide.sql`, senast ändrad i `ee5584a` (#49), oförändrad på main |
| Migrationsblob | `2ca28011ebfb8a7654ff16c4d32d8cfa6daf43df` |
| Databas | `zxxxmxrhvhxpvgqebqhb` |
| Supabase-version | `20261105152854` |
| Namn | `128_tak_per_ide` |
| Installationstid | 2026-11-05 15:28:54 UTC (16:28:54 svensk tid) |

## Körtext och verifiering

Körtexten består av följande rad, en radbrytning och sedan den oförändrade migrationsfilen utan filens sista radbrytning:

```sql
select set_config('zeus.drift_ja', '128 Tobias ja i chatten 2026-11-05: ja på allt', true);
```

| Kontroll | Utfall |
|---|---|
| Körtext md5, lokalt och lagrat | `93d362a73eeb4831c5a2b0227ab1fae7` |
| Körtext sha256, lokalt | `7da803fca428f3271e9f89cba2d624883c2ee3ee030883ff7a05a1e03522e826` |
| Torrkörning (samma fil som på main) | `zeus_selftest_tak_per_ide` 5/5, sedan avslutande exception (rollback) |
| Installation 15:28 | `apply_migration`: success |
| Självtest i drift | `zeus_selftest_tak_per_ide` 5/5 |
| DDL-vakt | 14 loggrader med driftmarkören, 0 utanför flödet |

## Advisors före och efter

| Rapport | Före | Efter |
|---|---:|---:|
| RLS enabled, no policy (INFO) | 13 | 13 |
| Security ERROR | 0 | 0 |
| Authenticated security-definer executable (WARN) | 132 | 135 |
| Leaked password protection (WARN) | 1 | 1 |

De tre nya raderna är avsiktliga, och torrkörningen förutsade dem (13/0/135/1):
- `zeus_ide_tak_sek` och `zeus_rad_kostnad_sek` läses av idévyn `zeus_ide_kostnad`, som körs med `security_invoker`. Vyn behöver därför `execute` för `authenticated`. Funktionerna lämnar bara ut tak och kostnad.
- `zeus_ide_satt_tak` är ägarens knapp. Den kräver `public.is_admin()`, och service_role och anon har ingen rätt till den.

**Ny baslinje för timpassets kontroll: 13/0/135/1.**

## Kvar

- Spärren `zeus_vaxel_ide_tak_guard` summerar rondens kostnad utan lås (Qodo, medium). Två reservationer för samma rond som görs exakt samtidigt kan därför båda komma igenom, och då kan ronden gå något över taket. Arbetsytans månadsbudget och 500-kronorstaket gäller fortfarande. Rättningen blir en egen liten migration: `pg_advisory_xact_lock` på rondens id före summeringen, med självtest.
- 132 (automatiska idéronder) kan nu köras. Den kräver eget driftflöde och ja enligt listan.
