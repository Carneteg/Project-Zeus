# Migration 228: skrivskyddad komponentavstämning, 2026-11-09

**Veckopunkt 5, befintliga PR #660. Provisorisk, ej klassificerad.**
Detta är läsbevis, inte en installation, ett nytt självtest eller ett ägarbeslut.

## Källa och metod

Avläst 2026-11-09 cirka 05:22 UTC via befintlig Supabase-anslutning till
`zxxxmxrhvhxpvgqebqhb`. Gitkälla main
`3efbfd2d0a38e5c85bde8609213371917fe34c9d`.
Original: `supabase/migrations/228_personuppgifter_nya_leverantorer.sql`, 1175 rader, SHA256
`6a6201fe2a020bf6464a386c241aba07d9fe55f736a3fd5b9ae6fb0bbf126473`.

Signaturerna slogs upp med `to_regprocedure`. Alla uttryckliga CREATE OR REPLACE-
kroppar extraherades med korrekt dollarcitering och valfritt public-prefix.
`md5(prosrc)`, SHA256 över UTF8-prosrc och `octet_length(prosrc)` jämfördes med
källan och senare definitioner på denna main. Det är inte filhash eller hash
över `pg_get_functiondef`.
**11 av 15 kroppar matchar original228; 4 matchar senare main.**
Språk, volatilitet, definer och search_path stämmer med respektive identifierad
källa; nuvarande ägare är postgres. Hela deklarationen/historiskt ägarskap
har inte verifierats.

## Funktionskroppar

| Signatur | Matchande källversion | MD5 över prosrc | Byte |
|---|---|---|---:|
| `zeus_ar_egen_cell(uuid)` | 228 | `d926f1573c20154e64444171b8c4d554` | 283 |
| `zeus_board_projects_cell_slug_guard()` | 228 | `0c58ef3d049869ad2b66e9e8db3dc001` | 812 |
| `zeus_datakategori_guard()` | 228 | `e11b33f91b8cb1fb51b863885c0e58a9` | 1187 |
| `zeus_datakategori_hinder(agent_tasks)` | 228 | `141cf902ef782f3186de48187627b384` | 1248 |
| `zeus_datakategori_markera_cellorder()` | 228 | `f31a7e9ab6c5ee84b2bf588a2f12bff4` | 1256 |
| `zeus_markera_intern_kod(uuid)` | 228 | `9a1b7312be07134796019992ba416dca` | 801 |
| `zeus_modell_anropbar_cell(uuid,text,text)` | 241 | `22cb5eed4e2cd24f4a0bd978c07960e2` | 104 |
| `zeus_modell_valbar_cell(uuid,text,text,text)` | 241 | `f363eb39ecdefe573753aa0bac53af12` | 111 |
| `zeus_order_cellundantag(uuid)` | 228 | `395dbec62dc695be9f04e5a966affecd` | 257 |
| `zeus_personuppgifter_anteckning_228(text,text)` | 228 | `4145520aec0c4ead8786bf5a2136f2de` | 1955 |
| `zeus_projekt_infra_sjalv_guard()` | 228 | `c1388cbc7d1e768d3f2e06ffe206a55c` | 678 |
| `zeus_selftest_nya_leverantorer_225()` | 241 | `5b6c7c044a067f1bfe35ffc8fcda5c68` | 8922 |
| `zeus_selftest_personuppgifter_228()` | 241 | `9865a7a103eb4824fdd7b19545855479` | 39374 |
| `zeus_uppdrag_intern_kod(uuid)` | 228 | `6975ed1a49b3b8a0924f4dc59ae1d16e` | 203 |
| `zeus_vaxel_egen_cell(uuid)` | 228 | `16deb6bf90199c696c13fe226b57e9a4` | 39 |

## Aktuella EXECUTE-rättigheter

Alla uttryckliga definitioner saknar EXECUTE för PUBLIC och anon.
Endast följande tilldelningar till authenticated/service_role finns:

| Signatur | authenticated | service_role |
|---|---|---|
| `zeus_modell_anropbar_cell(uuid,text,text)` | Nej | Ja |
| `zeus_modell_valbar_cell(uuid,text,text,text)` | Nej | Ja |
| `zeus_order_cellundantag(uuid)` | Nej | Ja |
| `zeus_uppdrag_intern_kod(uuid)` | Nej | Ja |
| `zeus_vaxel_egen_cell(uuid)` | Nej | Ja |

67 uttryckliga REVOKE/GRANT-rollvillkor från originalet stämmer med aktuell
effektiv ACL, inklusive de fyra dynamiskt omskrivna funktionerna nedan.
Ingen behörighetskontroll som app-/ägaranrop gjordes.

## Dynamiska omskrivningar och objektmetadata

228 ändrar också fyra installerade funktioner via DO-block. De räknas inte
som fyra ytterligare originalkroppar ovan. Deras fulla historiska omskrivning
har inte rekonstruerats. Följande aktuella markörer och fingeravtryck är lästa:

| Signatur | Aktuell markör | MD5 över prosrc | Byte |
|---|---|---|---:|
| `claim_next_task_ws(uuid,text[])` | t.datakategori <> intern_kod | `2908f4b4cb9671873b7f97a7be00e9bc` | 2114 |
| `claim_specific_task_ws(uuid,text[],uuid)` | t.datakategori <> intern_kod | `f23bce74d31f2654a19f0b7ff7be183e` | 2072 |
| `zeus_byggorder_byggare(uuid)` | valbar_cell + anropbar_cell | `224fbf04968ea33838901710f16b0d16` | 2509 |
| `zeus_byggorder_valj_modell(uuid,text,text,text,text,text,text)` | valbar_cell | `ed36cdc37b4756302d0bbb567532935c` | 2485 |

Alla fyra har search_path=public och ägare postgres; PUBLIC/anon/authenticated
saknar EXECUTE. service_role har det för båda claim-funktionerna och valj_modell,
men inte byggare. Markörnärvaro ensam bevisar inte hela kroppens korrekthet,
körbar åtkomst eller historik. Ärvd/default ACL och rollkedjan är fortsatt okända.

| Objekt | Aktuell observation | Gräns |
|---|---|---|
| datakategori | text NOT NULL, default kund; check exakt kund/intern_kod | Inga uppdragsrader lästa eller märkta |
| personuppgifter_ok | boolean NOT NULL, default true | Inga aktuella leverantörsrader/anteckningar eller historiska dataeffekter verifierade här |
| Fyra radtriggers | datakategori_guard på agent_tasks; markera_cellorder på zeus_byggorder; infra_sjalv_guard på zeus_projekt_infra; cell_slug_guard på board_projects; alla enabled O med timing/event/kolumn/funktionsmål enligt228 | Ingen trigger utlöst som prov |
| TRUNCATE | anon/authenticated/service_role saknar rättigheten på agent_tasks och board_projects | Endast aktuell katalog-ACL |
| workspace-kunddata-check | zeus_workspaces_kunddata_check saknas, vilket motsvarar senare241:s DROP | Original228 får inte återinföra äldre leverantörspolicy |

Fyra ersatta kroppar kommer från241: anropbar_cell, valbar_cell och de två
självtesten225/228. ar_egen_cell och cell_slug_guard är identiska i228/230;
originalmatchen visar inte vilken av dem som installerade den aktuella kroppen.
Ingen aktiv växelversion eller faktisk klass-/leverantörsrouting provades.

## Historik och okänt

DDL-filter `drift_marke like '228 Tobias ja%'`: **38 händelser**, alla
2026-11-06 12:56:41.444686UTC och utanfor_flodet=true. Typer: ALTER TABLE,
CREATE FUNCTION, CREATE TRIGGER, DROP FUNCTION och DROP TRIGGER. Inga
migrationsrader hittades via228-namn/markör eller originalets
CREATE OR REPLACE för personuppgifter_anteckning_228.

Lagrad original-SQL, DO-blockens dåvarande basdefinitioner, ordningsspärrens
utfall, historisk leverantörs-/workspace-/modellförmågedata, anteckningar,
växelns driftsättningsordning och full ärvd ACL-/ändringskedja återstår.
Dagens metadata får inte användas som bevis för originalets alla DML-satser.

## Slutsats och nästa handling

228 förblir **provisorisk, ej klassificerad**. Inget larm stängs, ingen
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
| `zeus_ar_egen_cell(uuid)` | `6da80c9d3a331ca95108077c036a6999d2ee6950175412c0ec42fdc27f6bf9e8` |
| `zeus_board_projects_cell_slug_guard()` | `02a99ae698433d39e522afff4b0ecc13add2a5546f403b173cdce2fe5dc8bc1c` |
| `zeus_datakategori_guard()` | `4e2aa2c3722ad211372202ade0ddb791f5238d3a04d601d0a8b4e3af70084b65` |
| `zeus_datakategori_hinder(agent_tasks)` | `477914e0ab2b6af2430db3c9df1424d83c2eb341a8758283b700a0b8bfb09d99` |
| `zeus_datakategori_markera_cellorder()` | `2ff771199bb5d9672f2bb77f4dca979ca24542874c9365464e9319035dd21f55` |
| `zeus_markera_intern_kod(uuid)` | `7820f931de9bfe15392f79e04d523648476e2a7c5a72940f4f6576555de39a42` |
| `zeus_modell_anropbar_cell(uuid,text,text)` | `a011210c12f1658b8ec70eeb896b67e32834a461229a7007982247eed24e5bed` |
| `zeus_modell_valbar_cell(uuid,text,text,text)` | `bf25ed4175ee7f3a2e5d3ce991afe4f4eaa15af2dc9dc299e1719379132c1ebc` |
| `zeus_order_cellundantag(uuid)` | `e02586267803eaf80dffdae46c2686662b24d0b29013c5375b05959f60426cf8` |
| `zeus_personuppgifter_anteckning_228(text,text)` | `509a491a8bf497c5681bc30f56f40fb8773fa8c5b19b9daa985c7812bc3a6ac4` |
| `zeus_projekt_infra_sjalv_guard()` | `0d8e19fd594309f06d7dbaa7f3c8b8d3d5754cd447e3617577a8209b5f69b870` |
| `zeus_selftest_nya_leverantorer_225()` | `593a4cc4afabaea7b241836ea4a7550f946f0ada47b09473318f5cf8078cd990` |
| `zeus_selftest_personuppgifter_228()` | `19d5dca492887a656f6f99abdceda3fd9e95860a054caf7d7471a8241305739f` |
| `zeus_uppdrag_intern_kod(uuid)` | `32cab94a447a83140b6d5a2791121e07a93aadc261e7ff89caf487b1676c57ac` |
| `zeus_vaxel_egen_cell(uuid)` | `e7331cf645c43d584eda7c57da88f81de4f6c65befd90bd192b4c8c3f47ff0c3` |
