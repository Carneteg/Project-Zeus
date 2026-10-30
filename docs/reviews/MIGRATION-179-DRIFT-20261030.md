# Migration 179 i drift (2026-10-30)

**Migration:** `179_moln_sjalvtest_total.sql`. Den ersätter bara `zeus_selftest_moln()` (048). I fallet "storlek per fil och totalt följer inställningarna" sätter provet nu totalgränsen till det som redan är sparat plus 100 kB, avrundat uppåt till hela kB. Tidigare satte det gränsen till 100 kB och blev rött så fort Rådet hade sparat mer än det. Vakten, gränserna (200 kB per fil, 5 000 kB totalt) och inställningarna ändras inte.

**Källa:** main `ea6adfb` (#333, squash av head `8e0dfab`). CI var grön på alla fyra obligatoriska kontroller för `8e0dfab`, och migrationsjobbet körde alla självtester.

**Fil:** sha256 `16f474001023b44e1153db6d8b9ad3cbc52a854a650073fe6697304cdafba255`.

**Ja:** Tobias sa 2026-10-30 "Merge 322 oc 333 kör 179". #322 var redan mergad, så "322" lästes som #332.

## Varför

Nattens självtester 2026-10-30 02:15 UTC visade `zeus_selftest_moln` 6/7. 10 filer på 147,9 kB i `docs/rad` gjorde att redan provets första fil på 55 kB nekades av totalgränsen på 100 kB.

## Torrkörning (08:5x UTC)

Claude körde hela filen inom `begin … rollback`:
- Självtestet gav 7/7.
- Efter rollback var funktionen den gamla, och båda gränserna var oförändrade (200 och 5 000).

## Drift

- version: `20261030090309`
- namn: `moln_sjalvtest_total_179`
- installerad med `apply_migration`, med den mergade filen som den är

## Kontroll efteråt

- **Självtest i drift:** `zeus_selftest_moln()` gav 7/7. Det kördes i en transaktion som rullades tillbaka. Totalgränsen var 5 000 efteråt.
- **Lagrad SQL-text:** 1 sats med md5 `349f2d70719deb1c0d0de7e5337dc80b`. Det är samma värde som filen ger byte för byte, så den lagrade SQL:en och filen är identiska.
- **Rättigheter:** varken `anon` eller `authenticated` får köra självtestet.
- **Säkerhetsrapport (advisors):** inga nya fynd. Antalet per kategori är detsamma som före 179: 12, 2, 90 och 1.

## Inte ändrat

- `zeus_cloud_files_guard` och gränserna `moln.checkpoint_fil_max_kb` och `moln.checkpoint_totalt_max_kb`.
- De övriga sex fallen i självtestet.
