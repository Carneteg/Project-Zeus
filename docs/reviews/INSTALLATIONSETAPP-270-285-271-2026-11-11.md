# Installationsetapp 270, 285 och 271 — beredskapskontroll

**Uppdatering:**270-provpaketet och faktisk återställning är nu byggda och
provade, driftkontroller12/12 iSupabase. Fullt native-ägarflöde är fortfarande
nätblockerat, inte godkänt. Se [aktuellt protokoll](NATIVE-270-2026-11-11.md).
Nedan bevaras den ursprungliga stoppkontrollen som historik.

Tobias beställde installationerna den 11 november 2026. Ingen ny ägarbekräftelse
behövs för den uttryckliga ordern. Beslutet för 270 registreras hashbundet i
DRIFT_JA.json genom denna ändring; posten måste vara på main före drift.

| SQL | Oförändrad käll-SHA256 | Beredskap |
|---|---|---|
| 270 | fa8319fa453c049271cd4cbb15b22cbc32079e4f4e8dfd750dc4cea1ee41ba7e | Saknar installerbart driftprov, dokumenterat native-/rollbackpaket och slutgranskning |
| 285 | f0248a44a974d453f0ced4a65727216b50863274d22f64a5e62c20a3e7aaeb5d | Main/CI/native/rollback gröna; motpartsgranskning enligt ROLLER återstår |
| 271 | ca6239c1177d6e532d0dad6f309e64eb57d664e5b5806069b29894ebc685472e | Tidigare hashbundet ägarja består; ska köras efter 285 |

## Verifierat stopp före produktionsskrivning

Ordinarie `forbered(['270'])` på main7a528865 stoppade eftersom 270 saknas i
DRIFT_JA. När enbart den beslutsposten finns kvarstår att SQL270 inte skapar
någon självtestfunktion och att den saknar ett hashbundet driftpaket.
`tests/db/baslinjehinder_270.sql` finns, men är uttryckligen ett isolerat CI-prov:
det byter session authorization och modifierar tillfälligt den nya funktionen.
Det får inte utan granskad adapter behandlas som färdigt produktionsprov.
STATUS270 kräver Supabase-gren och återställningsprov; inget sådant färdigt
kvitto hittades i repot. Den godkända QA-beroendelistan omfattar inte 270.

285:s installerbara driftpaket finns redan i scripts/driftpaket/699.json.
Native: fem giltiga populationer 26/26; kombination285+271 168/168 med alla
avvikande kontrollrader, katalog-/radåterställning och idempotens dokumenterade.
Kimis läsutlåtande på #733 är känt, men Tobias tidigare uttryckliga rollbyte
gällde268. Ingen tyst utvidgning eller oberoende själv-ACK påstås för285.

## Nästa genomförande

270 behöver en granskad adapter för rollbackbundna produktionsprov och ett
native-/återställningskvitto. Befintliga CI-testfall ska behållas. Därefter
slut-CI och motpartsgranskning. För285 återstår motpartsgranskning av exakt
mergad payload. Installationsordningen kan vara270,285,271; det bindande
beroendet mellan dessa tre är285 före271. Ett stopp i270 motiverar inte att
kringgå dess grind eller att ändra något test.

Varje klar migration körs separat med oförändrad mainfil, underhållsvakt,
rollbackbunden torrkörning med varje rå test-/felrad, apply_migration, efterprov,
lagrad körtexthash, DDL/advisors och kvitto i143. Ingen installation är gjord
av detta beredskapspass. Färsk ledger visar237/265/266/280 som installerade och
saknar270/285/271. Befintliga268/284 ska inte installeras igen.
