# Migration 245: skrivskyddad komponentavstämning, 2026-11-09

**Veckopunkt 5, befintliga PR #660. Provisorisk, ej klassificerad.**
Detta är läsbevis, inte en installation, ett nytt självtest eller ett ägarbeslut.

## Källa och metod

Avläst 2026-11-09 cirka 05:22 UTC via befintlig Supabase-anslutning till
`zxxxmxrhvhxpvgqebqhb`. Gitkälla main
`3efbfd2d0a38e5c85bde8609213371917fe34c9d`.
Original: `supabase/migrations/245_korningstak.sql`, 1252 rader, SHA256
`073f5d031d41ebb29f8b00af75ff79b615112ce529b4bacb7df970b723457857`.

Signaturerna slogs upp med `to_regprocedure`. Alla uttryckliga CREATE OR REPLACE-
kroppar extraherades med korrekt dollarcitering och valfritt public-prefix.
`md5(prosrc)`, SHA256 över UTF8-prosrc och `octet_length(prosrc)` jämfördes med
källan och senare definitioner på denna main. Det är inte filhash eller hash
över `pg_get_functiondef`.
**9 av 13 kroppar matchar original245; 4 matchar senare main.**
Språk, volatilitet, definer och search_path stämmer med respektive identifierad
källa; nuvarande ägare är postgres. Hela deklarationen/historiskt ägarskap
har inte verifierats.

## Funktionskroppar

| Signatur | Matchande källversion | MD5 över prosrc | Byte |
|---|---|---|---:|
| `zeus_byggorder_budget_svep()` | 252 | `d66ecaf8e831f9b86a831b579b351ee5` | 4581 |
| `zeus_byggorder_forbedomning_spara(uuid,jsonb)` | 261 | `ff01c8052fad1d1d08588e9962a34aa6` | 44527 |
| `zeus_forsok_logga(uuid,jsonb)` | 245 | `9483cbc51d9412c820462569c045924e` | 7585 |
| `zeus_forsok_snittkostnad(text,text,text)` | 245 | `96792acbccf48562531bbe578fb0a938` | 694 |
| `zeus_forsok_tak_golv(uuid,text,text,text)` | 245 | `fd707ab1b9f41253337e59bd5f5983a9` | 335 |
| `zeus_forsok_tak_golv(uuid)` | 245 | `841ba811ef607b023a5a2e50502c935b` | 150 |
| `zeus_forsok_tak(numeric,numeric,uuid,text,text,text)` | 252 | `f43fa3304ea1722c13012dced34e0ece` | 864 |
| `zeus_forsok_tak(numeric,numeric,uuid)` | 245 | `9d96ebbdc0e60777098a96e2f73524ed` | 172 |
| `zeus_korningstak_fraga(zeus_byggorder,uuid,zeus_forsok)` | 245 | `ed56fbb1f963e3b73cb07c53a28bc243` | 936 |
| `zeus_korningstak_omforsok_anvand(uuid)` | 245 | `1f57f8638a3eaa63157124fcf1c4e642` | 266 |
| `zeus_korningstak_omforsok_svep()` | 245 | `dfe05efc0b48329caa4154555edb8ea4` | 4172 |
| `zeus_korningstak_omforsok_tillatet(uuid,numeric)` | 245 | `e17ae610543bcd247ffa889b5be6b45a` | 293 |
| `zeus_selftest_korningstak_245()` | 253 | `31e453cedbaf19e02687034af0c7f030` | 204 |

## Aktuella EXECUTE-rättigheter

Alla uttryckliga definitioner saknar EXECUTE för PUBLIC och anon.
Endast följande tilldelningar till authenticated/service_role finns:

| Signatur | authenticated | service_role |
|---|---|---|
| `zeus_byggorder_forbedomning_spara(uuid,jsonb)` | Nej | Ja |
| `zeus_forsok_logga(uuid,jsonb)` | Nej | Ja |

52 uttryckliga REVOKE/GRANT-rollvillkor från originalet stämmer med aktuell
effektiv ACL. Ärvd/default ACL och historisk rollkedja är inte rekonstruerade.
Ingen behörighetskontroll som app-/ägaranrop gjordes.

## Senare versioner och historik

Original245:s budget_svep och det sexparametriga forsok_tak matchar nu252.
Förbedömningen matchar261 och självtestet matchar253. De övriga nio kropparna
matchar245. Senare definitioner är identifierade med båda hashmåtten och byteantal;
detta är inget omförsöks-, budget- eller resultatprov.

253:s självtest är en204-byte-omslutning som sätter sin provflagga och anropar
`zeus_fore253_selftest_korningstak_245()`. Den separata underliggande kroppen
har också lästs och matchar252 byte för byte:26150 byte,
MD5 `eb2c3daab71343a6f6dc458b18eb47cf`, SHA256
`3bf2b0a7649cfb43700738a1ddd336415aa3f507b32e18f40ce12a8677956ac8`.
Den ägs av postgres, är invoker med search_path=public och saknar EXECUTE för
PUBLIC/anon/authenticated/service_role. Detta belägger att det korta omslaget
inte är hela testkroppen; ingen funktion anropades och inga provclaims sattes.

DDL-filter `drift_marke like '245 Tobias ja%'`: **13 händelser**, alla
2026-11-06 16:34:12.987537UTC, CREATE FUNCTION och utanfor_flodet=true.
Inga migrationsrader hittades via245-namn/markör eller originalets
CREATE OR REPLACE för korningstak_omforsok_tillatet.

Originalet definierar13 funktioner och en ordningsspärr i DO-block; den
dåvarande spärrens utfall är inte verifierat här. Lagrad original-SQL,
installationsproveniens, hela senare kedjan och historisk ACL-/rollkedja saknas.
Inga försöks-, kostnads- eller budgetrader lästes. Aggregatberäkningarnas
datapopulation och faktisk omförsöks-/tidsgränsfunktion är inte provade.
Nattens daterade11/11 är ett separat loggbevis, inte en omkörning av denna kontroll.

## Slutsats och nästa handling

245 förblir **provisorisk, ej klassificerad**. Inget larm stängs, ingen
historikrad fylls i och ingen äldre SQL installeras om. Ingen applikationsfunktion,
självtest, plan, budgethöjning eller modell kördes i produktion. Inga nycklar,
budgetar, totaltak, loopskydd, scheman eller produktionsdefinitioner ändrades.
Ingen avbruten kostnadsåtgärd eller Supabase-provgren återupptogs. Kostnad för
chatt/anslutning/CI är okänd; inga betalda Zeus-modellprov.

Nästa är att samla saknad installations-/dataproveniens inom gällande mandat,
inte att reparera historik på gissning. Detta dokument kräver samma fulla
Gemini-granskning och CI som resten av #660; ingen egen ACK/merge.

## SHA256 över aktuella kroppar

Varje värde matchar den identifierade källversionen i kroppstabellen.

| Signatur | SHA256 över prosrc |
|---|---|
| `zeus_byggorder_budget_svep()` | `d0ac039a83fa53192088a82863db32e10139d732e901678ea27b2566e8fabe2d` |
| `zeus_byggorder_forbedomning_spara(uuid,jsonb)` | `b2b7efc642a00f21fd9d9f1607b5305fbc675d130a1640bd40202c3a5e9d7505` |
| `zeus_forsok_logga(uuid,jsonb)` | `8a7feb7070af33551aef7760a676a5566fcf3bfeb45b2c7bf1cb18c3aa405a64` |
| `zeus_forsok_snittkostnad(text,text,text)` | `6be28f93cd376bfea26567a6cf7c7656ba4b45ba9625f366d1c0b84d9a7ac7c6` |
| `zeus_forsok_tak_golv(uuid,text,text,text)` | `8d635d6126864d3f41d3a58f1ddaf819c96f103058c0ff38dd7fb7a21f696b28` |
| `zeus_forsok_tak_golv(uuid)` | `0460b6fef4ac3addc3dca49fabdd83b0a4a9a632512a1a229bb4522af5c4f2e5` |
| `zeus_forsok_tak(numeric,numeric,uuid,text,text,text)` | `d0116c78db94386c7b6050bfa19ea170d5084fca86e419b85c790766e4d4216f` |
| `zeus_forsok_tak(numeric,numeric,uuid)` | `a0bd0f3fb43e9b57f73ccf122ab764924eb2d2f34e1de3723fd86ef9ebe2de40` |
| `zeus_korningstak_fraga(zeus_byggorder,uuid,zeus_forsok)` | `3d8c7a1c4bdb2dabf65251a13912b05d49d53097a000d806e53bb082a221371c` |
| `zeus_korningstak_omforsok_anvand(uuid)` | `9bcee33ecb2b225aab289bfd08e6542d50d058fbfc62e1e4fd21582390e4359e` |
| `zeus_korningstak_omforsok_svep()` | `205bfbfc04b2cd8d6c44af2b87b66210d0c04c3ceabbac5732b24d620bbeea46` |
| `zeus_korningstak_omforsok_tillatet(uuid,numeric)` | `4b4f10905339c7dd83c0248468c0cad92b11a881e66b1e2dbf5addb35243bdb6` |
| `zeus_selftest_korningstak_245()` | `1db0ef8b77854992bb222612209c29d5d65586b9170d8ebda3ff11dfcb953668` |
