# Migration 229: skrivskyddad komponentavstämning, 2026-11-09

**Veckopunkt 5, befintliga PR #660. Klassning: provisorisk, ej klassificerad.**
Ingen installation, inget budgetbeslut och ingen ny självtestkörning.

## Källa och metod

Avläst 2026-11-09 cirka 04:30 UTC via befintlig Supabase-anslutning till
`zxxxmxrhvhxpvgqebqhb`. Källbas main
`3efbfd2d0a38e5c85bde8609213371917fe34c9d`. Originalfil:
`supabase/migrations/229_byggorder_budget.sql`, 2915 rader, SHA256
`e75da25093721825820f5ea1986d2d1831e25a7114517db5054b02e11aa3a3b5`.

Alla 29 CREATE OR REPLACE-funktioners dollarciterade kroppar extraherades.
Signaturerna slogs upp med `to_regprocedure`. För varje kropp jämfördes
`md5(prosrc)`, `encode(sha256(convert_to(prosrc,'UTF8')),'hex')` och
`octet_length(prosrc)` mot lokal källtext. Även schema-prefixet `public.`
hanterades vid sökningen efter senare definitioner.

**19 kroppar matchar original229; 10 matchar senare definitioner på main.**
Samtliga matchar den identifierade källans språk, volatilitet, definer och
`search_path=public`. Alla ägs nu av postgres. Det bevisar inte historisk
ägare, hela funktionsdeklarationen eller vilken transaktion som installerade dem.

## Kroppar och senare ersättningar

Källversionen är den fil vars kropp matchar båda hashmåtten och byteantalet.
Kroppshash är inte filhash eller hash över `pg_get_functiondef`.

| Signatur | Källversion | MD5 över aktuell prosrc | Byte |
|---|---:|---|---:|
| `zeus_byggdel_budget_golv(jsonb)` | 229 | `4a8a869a4d6ac704fd2e1c1659eec5a0` | 426 |
| `zeus_byggdel_stor(jsonb)` | 229 | `bf1504595c0ce1c79f305f403834be04` | 697 |
| `zeus_byggorder_budget_behov(uuid)` | 229 | `6fd886d22de109644eee9576ce7dca64` | 1052 |
| `zeus_byggorder_budget_hinder(uuid,numeric)` | 252 | `b6f53bc4d163c53363458f132ab04269` | 1468 |
| `zeus_byggorder_budget_las_projekt(uuid)` | 229 | `831e27b4996103d41863cf8aa4b735bf` | 120 |
| `zeus_byggorder_budget_las(uuid)` | 229 | `bcda7f494bc461bc998594cdb5bce001` | 122 |
| `zeus_byggorder_budget_sjalv_felko(uuid,numeric,text,text,jsonb)` | 229 | `6c043921fe44e51a3b220798830cf4b9` | 2649 |
| `zeus_byggorder_budget_sjalv_tak(uuid,boolean,text)` | 229 | `5db7fae3bb01f43f46a95f014de71f40` | 2575 |
| `zeus_byggorder_budget_sjalv(uuid,numeric,text,text,jsonb)` | 229 | `3bb68d6ea08b298ee4e10f1e9d310ed7` | 1333 |
| `zeus_byggorder_budget_skriv(uuid,numeric,text,text,text,text)` | 229 | `874a90f71abb0dbc1a401996a1954a1a` | 1480 |
| `zeus_byggorder_budget_svep()` | 252 | `d66ecaf8e831f9b86a831b579b351ee5` | 4581 |
| `zeus_byggorder_budget_zeus(uuid,numeric,text)` | 229 | `56ab5a5fbc987abe105194a21e8d0e81` | 1349 |
| `zeus_byggorder_budgetstopp(uuid)` | 229 | `782bc6150121c2f22efb7ba35cb11051` | 525 |
| `zeus_byggorder_forbedomning_spara(uuid,jsonb)` | 261 | `ff01c8052fad1d1d08588e9962a34aa6` | 44527 |
| `zeus_byggorder_granskad(uuid,boolean,text)` | 261 | `f7aabc896b1ac4c1dcde77490327801d` | 5504 |
| `zeus_byggorder_hoj_budget(uuid,numeric,text)` | 229 | `add2c4ec8a7e801b2da08f90ee119ae6` | 3086 |
| `zeus_byggorder_kor_igen(uuid,uuid,boolean,text,text)` | 243 | `dfc192e9522d817c5067d5c58ce33992` | 1443 |
| `zeus_byggorder_modellval_saknas_logga(jsonb)` | 229 | `34051a4ba2483713bb15fe2b36342c24` | 579 |
| `zeus_byggorder_nasta(uuid)` | 229 | `f88903d7c353683d5937a82703e8fc59` | 3849 |
| `zeus_byggorder_valj_auto(uuid)` | 229 | `b59272b56e6d7223a6bbe16d342da4c3` | 8869 |
| `zeus_byggorder_vantar(uuid)` | 250 | `f8844222d473c670a912349b314192f9` | 2806 |
| `zeus_byggplan_godkann_intern(uuid,text)` | 229 | `52137acd6886b4a1b2aedf2b474cfc87` | 1723 |
| `zeus_byggplan_planeringsmal(uuid)` | 230 | `616c432eef4c0830f7af4e0f31d0d2be` | 4483 |
| `zeus_selftest_byggorder_budget_229()` | 252 | `42e4a19825f6f42ed8e5101f9920906e` | 84294 |
| `zeus_sjalv_mergad(uuid,text)` | 229 | `0903ddc18a662b6774b23831748edeed` | 2463 |
| `zeus_sjalv_svar()` | 229 | `9f11061abe6e341ebc0b5e7c5ac5400b` | 2034 |
| `zeus_sjalvandring_angra(bigint)` | 261 | `75cab0ea773a1eb1aeb444d6d21d1444` | 3818 |
| `zeus_stoppvakt()` | 261 | `66e8ddd0eca842898bb18477a7060608` | 16966 |
| `zeus_uppdrag_byggorder_budget()` | 229 | `0a087dbe6a4000cb6f8cd216c1cdca9b` | 221 |

De senare kropparna kommer från 230 (planeringsmall),243 (återstart),250
(väntan),252 (budgethinder, svep och självtest) samt 261 (förbedömning,
granskning, ångra och stoppvakt). Den röda229-sviten är alltså252:s version
i aktuell drift, inte original229. #673:s271 innehåller en separat framåtriktad
fixturrättning; dess lokala/CI-resultat är inte ett produktionsresultat här.

## Aktuella rättigheter

Alla 29 saknar EXECUTE för PUBLIC och anon. De enda observerade tilldelningarna
till authenticated eller service_role är:

| Signatur | authenticated | service_role |
|---|---|---|
| `zeus_byggdel_stor(jsonb)` | Ja | Ja |
| `zeus_byggorder_budget_zeus(uuid,numeric,text)` | Nej | Ja |
| `zeus_byggorder_forbedomning_spara(uuid,jsonb)` | Nej | Ja |
| `zeus_byggorder_granskad(uuid,boolean,text)` | Nej | Ja |
| `zeus_byggorder_hoj_budget(uuid,numeric,text)` | Ja | Nej |
| `zeus_byggplan_planeringsmal(uuid)` | Nej | Ja |
| `zeus_sjalv_mergad(uuid,text)` | Nej | Ja |
| `zeus_sjalvandring_angra(bigint)` | Ja | Nej |

116 rollvillkor från original229:s uttryckliga REVOKE/GRANT-satser har jämförts
mot aktuell effektiv EXECUTE-rättighet och stämmer. Det omfattar också upprepad
REVOKE av budgetlåset; antalet är inte antal unika rättigheter. Rättigheter
som originalet lämnar ärvda/orörda och hela default-ACL-/rollkedjan är inte
rekonstruerade. Inga provanrop som ägare, anon eller serverroll gjordes.

## Andra objekt och historik

| Del av229 | Avläst efterbild | Begränsning |
|---|---|---|
| Två budgetgolvsinställningar | liten 15/stor 50; standard 15/50; typ heltal, min0/max500 | Aktuella metadata, ingen ändring eller historisk proveniens |
| `zeus_uppdrag_budget_z_byggorder` | BEFORE UPDATE, FOR EACH ROW på agent_tasks; rätt funktionsmål; enabled O | Definition matchar229; ingen order-/uppdragsändring utförd |
| Befintlig budgetvakt | `zeus_uppdrag_budget_guard`: BEFORE INSERT OR UPDATE, enabled O | Äldre objekt, inte skapat av229; ingen full körningsverifiering |
| Självändringens check | Ursprungliga sex värden inklusive budget och senare fas/merge/kanvas/omforsok/nasta_atgard/arende/utredning/tid/reservation | Att köra original229 igen skulle återställa bort senare värden |
| Markerad DDL | 34 händelser, samtliga 2026-11-06 11:59:42.243287UTC och utanfor_flodet=true | Inte bevis på DML, full satskedja eller godkänd installation |
| Lagrad migrations-SQL |0 matchningar efter229 i namn,229-markör eller originalets CREATE OR REPLACE för budget_las_projekt | Ingen lagrad original-SQL hittad; extern logg kan finnas |

DDL-sökning: `drift_marke like '229 Tobias ja%'`. Kommandotyper: ALTER TABLE,
CREATE FUNCTION, CREATE TRIGGER och DROP TRIGGER. Kataloger, två uttryckligt
utpekade inställningsmetadata och DDL-loggens aggregat lästes. Ingen privat
beslutskö, budgethistorik för projekt eller order-/planpayload hämtades.

## Återstående bevis och nästa handling

- Full original-SQL och transaktions-/installationsproveniens saknas.
- Originalets DO-block ändrar 201:s självtest efter katalogläsning. Hela den
  historiska omskrivningskedjan och ordningsspärrens dåvarande resultat har
  inte rekonstruerats; kroppstabellen omfattar bara originalets 29 definitioner.
- Insättningen av golvinställningarna använder ON CONFLICT DO NOTHING. Dagens
  15/50 visar inte att just229 skrev dem eller deras historiska för-/efterbild.
- Historisk budgetdata, ärvda ACL och full senare constraint-/triggerkedja
  återstår. Ingen budgethöjning, köomstart eller låskonkurrens provades i drift.

229 förblir **provisorisk, ej klassificerad**. Inget larm stängs, ingen
historikrad fylls i och ingen äldre SQL återinstalleras. Supabase-provgren och
rollback-prov för 268/271 är fortsatt egna, ej verifierade grindar; den avbrutna
kostnadsåtgärden återupptas inte här. Budget, nycklar och scheman oförändrade.
Chatt/anslutning/CI-kostnad okänd; inga betalda Zeus-modellprov startade.

## SHA256 över aktuella kroppar

Varje värde nedan matchar källversionen i kroppstabellen.

| Signatur | SHA256 över prosrc |
|---|---|
| `zeus_byggdel_budget_golv(jsonb)` | `547929ba434a1742a740e944a31865c9b2584f14e3ca5e129604e1bcc45430be` |
| `zeus_byggdel_stor(jsonb)` | `5a15bcfa6f4be07f09c5f8d6cc691350ba0f3e8211d921c77a16ee55f1b0e3bb` |
| `zeus_byggorder_budget_behov(uuid)` | `8dba2c6d69a1f42eda62cf736fde1f4aa8112e710bc79a2a772da4a57dd35e1d` |
| `zeus_byggorder_budget_hinder(uuid,numeric)` | `1a89b17de6aa84e7e558c8763255500263daec1716e7aff75305a59406542a5c` |
| `zeus_byggorder_budget_las_projekt(uuid)` | `de4985230d0df72c9808555df2ec1e48a3572de1d326160c4af9295e0b42f620` |
| `zeus_byggorder_budget_las(uuid)` | `57e942671fcf89e49631acf8638361644835f12bd380197f7fe4a7340a6d8a80` |
| `zeus_byggorder_budget_sjalv_felko(uuid,numeric,text,text,jsonb)` | `a579723079517f3e418f035b55fccfc1d6051a655e25c7315ea108ca55b0da04` |
| `zeus_byggorder_budget_sjalv_tak(uuid,boolean,text)` | `eef8b880c568e2abd69bb22715401922e993333129acdf3165253c0ec8878b70` |
| `zeus_byggorder_budget_sjalv(uuid,numeric,text,text,jsonb)` | `cb5a77c4153d8517604f94d8b168a5b6045360a9811b90427255758e05cf4403` |
| `zeus_byggorder_budget_skriv(uuid,numeric,text,text,text,text)` | `d5118299042ea8b415f89c8e1268301fc62e7b9d98c0865db20eb64f66bb2e3a` |
| `zeus_byggorder_budget_svep()` | `d0ac039a83fa53192088a82863db32e10139d732e901678ea27b2566e8fabe2d` |
| `zeus_byggorder_budget_zeus(uuid,numeric,text)` | `8e669edfde4392f3e4b39be9545727bcbd0fe794d7c70d6c6de49dc664c4bcbc` |
| `zeus_byggorder_budgetstopp(uuid)` | `ee81afca1bbc7624176ee8bbca5445d53c2bf3215512092f68cfa08293f58363` |
| `zeus_byggorder_forbedomning_spara(uuid,jsonb)` | `b2b7efc642a00f21fd9d9f1607b5305fbc675d130a1640bd40202c3a5e9d7505` |
| `zeus_byggorder_granskad(uuid,boolean,text)` | `f76f7b39b9f7adbf404a1879cc9dfdac80ccd7bab2f59316cfac9d84ca74a8c2` |
| `zeus_byggorder_hoj_budget(uuid,numeric,text)` | `5a5874daec8b3ebf2a3b1589b9f6987bfd2ce92243facbbf8f1086019fe7cafa` |
| `zeus_byggorder_kor_igen(uuid,uuid,boolean,text,text)` | `68a777c3ee61d11303ce2d7ddc84a93face835ff95cf5dbee25ba981cde43868` |
| `zeus_byggorder_modellval_saknas_logga(jsonb)` | `ca769e29784af6c9d24eeb89664ece4e7d093a84cbb9797c9c5737110a04034b` |
| `zeus_byggorder_nasta(uuid)` | `f269507f83fc7f5af6d32471d9733c2fede21401fc1d02fcee667fe0deef78ed` |
| `zeus_byggorder_valj_auto(uuid)` | `daeb410d5811e46eced24115f75605a9b51b411cd4aff34c996e896a1884eacb` |
| `zeus_byggorder_vantar(uuid)` | `2d93d9d38ee3ec2560dbe3bee81667fad0875071184183d7f55cf19ad8fd454e` |
| `zeus_byggplan_godkann_intern(uuid,text)` | `f46cb4102e2d8298051a9cad09992c8d676c4275f16f6de5f0d55eea81828e5f` |
| `zeus_byggplan_planeringsmal(uuid)` | `647b796adc6a38b282596dcb480227953b65394d3b82e67425fdaa4573d5b141` |
| `zeus_selftest_byggorder_budget_229()` | `a9a77a65666f064185310d89fc524bd741540a6da978eae36296cc6ec5ea9f14` |
| `zeus_sjalv_mergad(uuid,text)` | `99112549766f986d50f1e80b0d37289bddbeabc79f4790e00506fc0d526ee389` |
| `zeus_sjalv_svar()` | `768a2f4919df399986d4cbe601e48002d1e9d64c253d035e11051195d9484a25` |
| `zeus_sjalvandring_angra(bigint)` | `87ea7d3d160038e37d20be5ccbe5cd222c05c618b441e227dd2eca67a50ab597` |
| `zeus_stoppvakt()` | `49110e1d7f6992d1e843f7b1f2d14c865c44e8a94ff4850d562c99a40f8c3c78` |
| `zeus_uppdrag_byggorder_budget()` | `4ade9df750c4d22f1a39258191bbf27a9b74edf8c38ce2e355920a251544a1e6` |
