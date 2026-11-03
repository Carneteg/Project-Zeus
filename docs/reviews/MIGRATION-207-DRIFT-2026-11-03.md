# Migration 207 i drift (2026-11-03)

Tobias i chatten 2026-11-02: "ja merga 433, köra 207 efter 206" och "kör 207". PR #433 mergades som `d267131`.
Driften väntade på att Supabase-kopplingen släppte igenom SQL som innehåller drop; 2026-11-03 ("kolla nu") gick det.

## Vad 207 gör
- Ingen fast tidsgräns för ett bygge. Förbedömningen uppskattar tiden (`zeus_forsok_tid_prognos`: modellens bedömning eller orderns egen historik, högst 180 min).
- Saknar ordern en godkänd tid som räcker frågar Zeus ägaren i beslutskön (`fragat_av='tidsestimat'`, "Rekommendation: Ja – godkänn N min"). Inget byggs förrän ägaren svarat.
- Ägarens ja verkställs direkt av triggern `zeus_tidsbeslut_svar`: `zeus_byggorder.godkand_min` sätts och delen körs igen. Nej: delen står still.
- Tidstaket blir godkänd tid plus 20 % (`zeus_tid_tak_min`, högst 200 min). Molnsvepet avslutar en körning efter dess egen tidsgräns (`zeus_moln_korning_timeout_min`).
- Ny kolumn `zeus_byggorder.godkand_min` (tom) och tabellen `zeus_tidsbeslut` (bara ägaren läser). Inga befintliga data ändras.

## Driftflödet
| Steg | Resultat |
|---|---|
| 1. Filen på main | `supabase/migrations/207_tidsestimat.sql`, md5 `a912c317…` (med sista radbrytningen) och `5e11bec3…` (utan) |
| 2. Torrkörning | Hela texten som en dollarciterad sträng i ett DO-block med md5-kontroll, `execute`, de fem självtesterna och `raise`. Resultat: tidsestimat 3/3, forbedomning 9/9, styrskydd 9/9, tak_golv 3/3, projekt_puls 3/3. Inget sparades. |
| 3. `apply_migration` | Version `20261103043957`, namnet `207_tidsestimat` |
| 4. Självtester i drift | tidsestimat 3/3, forbedomning 9/9, styrskydd 9/9, tak_golv 3/3, projekt_puls 3/3 |
| 5. md5 | Den lagrade texten `5e11bec321a838be099b65358261063f` är identisk med filen utan sista radbrytningen |
| 6. Advisors (säkerhet) | 13 INFO / 0 ERROR / 124 WARN `authenticated_security_definer_function_executable` / 1 annan WARN. Oförändrat mot baslinjen 13/0/124/1 (de nya funktionerna är inte nåbara för API-rollerna). |

## Läget efter driften
- Polymorphic Del 4 (uppdrag `9cbcb4a1`) ligger i felkön och inga ägarbeslut väntar. Tidsfrågan kommer när delen körs igen: förbedömningen ser försöket som stoppades vid 15 min efter 24 av 40 steg och föreslår 25 min (tak 30 min, molnet 45 min). Att köra igen kostar och kräver Tobias ja.

## Nästa steg
- Merge av detta kvitto efter Tobias ja.
- 208 (#436) kan mergas och köras efter eget ja, nu när 207 är i drift.
