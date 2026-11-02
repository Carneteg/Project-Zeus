# Migration 205 i drift (2026-11-02)

Tobias i chatten 2026-11-02: "ja merge 427 och 426 och kör 205". PR #426 mergades som `686fcff`.

## Vad 205 gör
Kostnadstaket för ett försök får ett golv ur orderns egen historik. Har ett tidigare försök på ordern stoppats vid kostnadstaket blir taket minst dubbla den kostnaden, men aldrig mer än det som är kvar av orderns budget. Utan sådan historik gäller 203:s regel: 1,5 × prognosen.
- `zeus_forsok_tak_golv(order)` ger golvet.
- `zeus_forsok_tak(prognos, kvar, order)` räknar taket.
- `zeus_byggorder_forbedomning_spara` är kopierad från 203. Det enda som ändras är att taket nu räknas med ordern.
- Inga data ändras.

Bakgrund: Del 4 fick 9,78 kr i tak. Prognosen räknade med 3 000 utdatatoken, och bygget stoppades efter 19 av 40 steg och 10,05 kr.

## Driftflödet
| Steg | Resultat |
|---|---|
| 1. Filen på main | `supabase/migrations/205_tak_golv.sql`, md5 `67e31228…` (med sista radbrytningen) och `7b6153d8…` (utan) |
| 2. Torrkörning | Hela texten i ett DO-block med md5-kontroll, sedan självtestet och `raise`. 3/3, och `zeus_selftest_forbedomning` gav 9/9. Inget sparades. |
| 3. `apply_migration` | Version `20261102165100`, namnet `tak_golv` |
| 4. Självtester i drift | `zeus_selftest_tak_golv` 3/3. Oförändrade: `zeus_selftest_forbedomning` 9/9 och `zeus_selftest_forsokskostnad` 4/4. |
| 5. md5 | Lagrad text `7b6153d88cf52f76326c7d4af5680780` är identisk med filen utan sista radbrytningen |
| 6. Advisors (säkerhet) | 13 INFO / 0 ERROR / 123 WARN `authenticated_security_definer_function_executable` / 1 annan WARN. Oförändrat mot baslinjen 13/0/123/1. |

## För Del 4
`zeus_forsok_tak(6.52, kvar, Del 4)` ger nu 20,09 kr, alltså dubbla 10,05 kr. Nästa steg är Kör igen på Del 4.
