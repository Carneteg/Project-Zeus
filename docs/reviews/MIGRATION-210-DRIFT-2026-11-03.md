# Migration 210 i drift (2026-11-03)

Tobias i chatten 2026-11-03: "ja merga 442 och kör 210", sedan "kör 210 utan torrkörning". PR #442 mergades som `8427573`.

## Vad 210 gör
- Styrningsgrinden C: ägarens fyra kontroller, bara ägaren (is_admin).
  - **Korrigera riktning:** `zeus_riktning_korrigera` lägger ett planeringsuppdrag med ägarens instruktion först. Zeus föreslår en ny planversion, och inget byggs på den före ja.
  - **Överstyr beslut:** `zeus_beslut_overstyr` gäller förbedömningens modell, godkänd tid och delning. Nästa förbedömning följer ägarens val. Budget, tak och granskare från en annan leverantör kontrolleras som förut.
  - **Pausa vid säkert checkpoint:** `zeus_projekt_pausa_checkpoint` och `zeus_projekt_ateruppta`. Det som pågår får bli klart. Under tiden startar ingen ny order, molnkörning, molnuppdrag, lokalt projektuppdrag eller stoppvaktsfråga.
  - **Ångra eller återställ:** `zeus_aterstall_forhandsvisa` och `zeus_aterstall` för kod (till `verifierad_sha` via en återställnings-PR; aldrig force-push och aldrig mot main), plan (en ersatt plan blir ett nytt förslag) och autonomi (Zeus senaste självändring ångras).
- `zeus_overstyrningar` är append-only. En överstyrning skriver aldrig över historiken.
- Nya tabeller: `zeus_overstyrningar`, `zeus_projekt_paus` och `zeus_kod_aterstallningar`.
- Sju funktioner är ersatta och kopierade i sin helhet, var och en med ett tillägg:
  - `zeus_byggorder_forbedomning_spara` (207)
  - `zeus_stoppvakt` (208)
  - `zeus_moln_nasta_bygge` (190)
  - `zeus_byggorder_nasta` (185)
  - `zeus_projekt_dispatch` (143)
  - `zeus_moln_nasta_uppdrag` (174)
  - `zeus_projekt_tidslinje` (209), som får steg-typen `overstyrning`
- Inga befintliga data ändras.

## Driftflödet
| Steg | Resultat |
|---|---|
| 1. Filen på main | `supabase/migrations/210_styrkontroller.sql`, 146 780 byte. md5 `cfc4e7ee…` med sista radbrytningen och `73061767…` utan. |
| 2. Torrkörning | **Hoppades över med Tobias ja** ("kör 210 utan torrkörning"). Två försök (07:5x och 08:0x) fick inget svar på Supabase-frågan inom tidsgränsen, och inget kördes. Migrationen körs som en helhet, så ett fel hade inte sparat något. |
| 3. `apply_migration` | Version `20261103094431`, namnet `210_styrkontroller` |
| 4. Självtester i drift | styrkontroller 9/9, tidslinje 6/6, forbedomning 9/9, tidsestimat 3/3, styrskydd 9/9 |
| 5. md5 | Den lagrade texten `73061767af57d960145cab0072e01d2d` är identisk med filen utan sista radbrytningen |
| 6. Advisors (säkerhet) | 13/0/131/1. +6 `authenticated_security_definer_function_executable` för ägarens sex RPC:er (`zeus_riktning_korrigera`, `zeus_beslut_overstyr`, `zeus_projekt_pausa_checkpoint`, `zeus_projekt_ateruppta`, `zeus_aterstall_forhandsvisa`, `zeus_aterstall`). Det var väntat: alla är security definer och nekar alla utom ägaren (självtestets fall f). `zeus_projekt_tidslinje` fanns redan med. Ny baslinje 13/0/131/1. |

## Kvarstående risk
Ett uppdrag som redan väntade när projektet pausades kan tas av den lokala workern (`claim_next_task_ws`). Den har inget pausvillkor. PC-workern är avstängd (molnet äger allt), så det har ingen verkan i praktiken. Om den lokala vägen startas igen behöver den samma villkor.

## Nästa steg
D: Kommandobryggan v3 får sektionen Tidslinje och de fyra knapparna, cirka 3–4 h. Det kräver ett eget ja.
