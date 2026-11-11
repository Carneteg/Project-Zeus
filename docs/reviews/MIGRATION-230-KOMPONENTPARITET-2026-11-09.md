# Migration 230: skrivskyddad komponentavstämning, 2026-11-09

**Veckopunkt 5, befintliga PR #660. Klassning: provisorisk, ej klassificerad.**
Detta är katalog- och källbevis, inte en installation, en provgren eller ett nytt
självtestresultat. Ingen plan eller fas har startats eller ändrats.

## Källa och metod

Avläst cirka **2026-11-09 01:32–01:35 UTC**, med befintlig Supabase-anslutning
till `zxxxmxrhvhxpvgqebqhb`. Gitkälla: main
`3efbfd2d0a38e5c85bde8609213371917fe34c9d`.
Original: `supabase/migrations/230_nasta_steg.sql`, 2387 rader,
fil-SHA256 `8d9353491c23303207fb2359e9f455d9e72163d45fa2d6b737f9eda1fb235fd8`.

Alla 24 CREATE OR REPLACE-funktioners dollarciterade kroppar extraherades ur
källfilen. Signaturerna slogs upp med `to_regprocedure`; MD5,
`encode(sha256(convert_to(prosrc,'UTF8')),'hex')` och `octet_length(prosrc)`
jämfördes med lokalt beräknade värden. Språk, volatilitet, definer,
search_path, ägare och effektiva EXECUTE-rättigheter lästes ur katalogerna.

**20 kroppar matchar original230 med båda hashmåtten och byteantalet.**
Fyra avviker från original230 men matchar senare definitioner på samma main:

| Funktion | Nuvarande kropp matchar källfil | Gräns för beviset |
|---|---|---|
| `zeus_nasta_plan_hinder(uuid)` | 237_projektimport.sql | Aktuell kropp, inte ett nytt prov av baslinje-/planspärren |
| `zeus_sjalvandring_angra(bigint)` | 261_incidenter_utreds.sql | Äldre230 får inte återställa bort senare stöd för ångra |
| `zeus_stoppvakt()` | 261_incidenter_utreds.sql | Matchar inte den föreslagna270; ingen installation av270 härleds |
| `zeus_selftest_nasta_steg_230()` | 262_beteende.sql | Källparitet, inte en exekverad eller grön svit |

På samtliga 24 matchar även språk, volatilitet, definer och search_path den
ovan identifierade källversionen. Alla ägs nu av postgres. Det bevisar inte
vilken transaktion som installerade dem eller deras historiska ägarskap.

## Funktionskroppar: aktuella fingeravtryck

Källversion230 nedan betyder MD5, SHA256 och byteantal lika original230.
237/261/262 betyder samma tre jämförelser mot den senare filen på main.
Kroppshashar är varken filhashar eller hash över `pg_get_functiondef`.

| Signatur | Matchande källversion | Aktuell MD5 över prosrc | Byte |
|---|---:|---|---:|
| `zeus_ar_egen_cell(uuid)` | 230 | `d926f1573c20154e64444171b8c4d554` | 283 |
| `zeus_board_projects_cell_slug_guard()` | 230 | `0c58ef3d049869ad2b66e9e8db3dc001` | 812 |
| `zeus_byggorder_plan_klar()` | 230 | `1c8637fc7fddecbbad4666b4e038b8b1` | 77 |
| `zeus_byggplan_ar_klar(uuid)` | 230 | `3574746e55452303641024dd7079f206` | 412 |
| `zeus_byggplan_gallande(uuid)` | 230 | `3f1e97cf9734add580521d483febffd6` | 181 |
| `zeus_byggplan_klar_backfill()` | 230 | `43f780818d4dbf5ffb8d5a3dee7c7dc9` | 691 |
| `zeus_byggplan_markera_klar(uuid)` | 230 | `708a5d50b6bba87ae28bc817d9e2e929` | 667 |
| `zeus_byggplan_planera()` | 230 | `11ddac1ea09c25c2bae4e2934daa593b` | 1267 |
| `zeus_byggplan_planeringsmal(uuid)` | 230 | `616c432eef4c0830f7af4e0f31d0d2be` | 4483 |
| `zeus_byggplan_ur_uppdrag()` | 230 | `33e565669d085ac41300dc135b82378d` | 1930 |
| `zeus_fasgrind_svep()` | 230 | `02b3b2e66292394befdcf0ecb5f53d33` | 868 |
| `zeus_nasta_plan_hinder(uuid)` | 237 | `e8a78d7742c3d978bf729948045f88e0` | 4542 |
| `zeus_nasta_plan_lagg(uuid,text)` | 230 | `5b697c0bdd340fefc9a78704b3ff4135` | 813 |
| `zeus_projekt_bygg_guard()` | 230 | `2f72ca13ff1bf845efdb9e55331bae77` | 1014 |
| `zeus_projekt_bygg_tillatet(uuid)` | 230 | `edd1f8c96ecb028d14ec3b7295a9ee16` | 265 |
| `zeus_projekt_puls()` | 230 | `bf7c105727285d83c9c7229ac320b6a8` | 5104 |
| `zeus_projekt_tidslinje(uuid)` | 230 | `b5f59b1a4f13333f5194738223164fdc` | 20178 |
| `zeus_selftest_nasta_steg_230()` | 262 | `6a81bd684e4b1653a9b6683bc65fecc1` | 46801 |
| `zeus_sjalvandring_angra(bigint)` | 261 | `75cab0ea773a1eb1aeb444d6d21d1444` | 3818 |
| `zeus_steg_auto_max()` | 230 | `101ae94b5c6da3fa9122a65a0470e525` | 10 |
| `zeus_steg_auto(uuid)` | 230 | `60d56c9845ad99ce8b076c0b51343608` | 6349 |
| `zeus_steg_begar(uuid)` | 230 | `13cf2d429730c2a2decbade919895db2` | 3366 |
| `zeus_steg_verkstall(uuid)` | 230 | `8f6a275402a3535ea5f0099f5e673d87` | 2646 |
| `zeus_stoppvakt()` | 261 | `66e8ddd0eca842898bb18477a7060608` | 16966 |

## Aktuella rättigheter

PUBLIC och anon saknar EXECUTE på samtliga 24. Följande har EXECUTE för
authenticated eller service_role; alla övriga saknar det för båda rollerna:

| Signatur | authenticated | service_role |
|---|---|---|
| `zeus_byggplan_gallande(uuid)` | Ja | Ja |
| `zeus_byggplan_planeringsmal(uuid)` | Nej | Ja |
| `zeus_projekt_bygg_guard()` | Nej | Ja |
| `zeus_projekt_bygg_tillatet(uuid)` | Nej | Ja |
| `zeus_projekt_puls()` | Ja | Nej |
| `zeus_projekt_tidslinje(uuid)` | Ja | Nej |
| `zeus_selftest_nasta_steg_230()` | Nej | Ja |
| `zeus_sjalvandring_angra(bigint)` | Ja | Nej |
| `zeus_steg_auto_max()` | Ja | Ja |
| `zeus_steg_auto(uuid)` | Nej | Ja |
| `zeus_steg_begar(uuid)` | Ja | Nej |
| `zeus_steg_verkstall(uuid)` | Ja | Nej |

De uttryckliga återkallelserna och tilldelningarna i original230 stämmer med
observerade rättigheter. Vissa service_role-rättigheter lämnas orörda av filen;
hela den ärvda/defaulta ACL-kedjan är inte rekonstruerad. Rättighetskontrollen
är katalogläsning, inte en provkörning som ägare eller appanvändare.

## Övriga objekt och eftervillkor

| Del av230 | Faktisk observation | Bevisets gräns |
|---|---|---|
| Planstatus och klar_at | `klar_at` finns som timestamptz; status-checken tillåter exakt forslag/godkand/ersatt/avslagen/klar | Bevisar inte den historiska återfyllningen av planer |
| Självändringens check | Innehåller budget och fas samt senare merge/kanvas/omforsok/nasta_atgard/arende/utredning/tid/reservation | Ursprungliga230 skulle återställa bort senare värden; kör inte om blint |
| Två installerade triggers | `zeus_byggorder_z_plan_klar` och `zeus_board_projects_cell_slug_guard` finns, enabled O; timing, event, WHEN och funktionsmål motsvarar230 | Ingen order-/slugändring körd för att utlösa dem |
| Befintlig byggvaktstrigger | `zeus_projekt_bygg_guard` finns och är enabled O, BEFORE INSERT/UPDATE på board_projects; kroppen matchar230 | Det tidigare triggerobjektet skapas inte av230 |
| Vyer | zeus_cell_ekonomi, zeus_roadmap och zeus_fasgrind_status finns som vyer, ägare postgres, security_invoker=true; anon SELECT=false, authenticated/service_role SELECT=true | Full SELECT-definition och ärvd service_role-ACL har inte jämförts med hela ändringskedjan |
| TRUNCATE-spärr | anon/authenticated/service_role saknar TRUNCATE på både board_projects och agent_tasks | Aktuell ACL; inga rader raderades som prov |
| Planväntans inställning | bygge.nasta_plan_min_timmar: värde1, standard1, min0, max168 | Visar nuvarande efterbild, inte när den skrevs |
| Befintligt cron-jobb | zeus-fasgrind-svep är active, schema `41 * * * *` | Konfiguration är inte körnings-/leveransbevis |

Cron-kommandot är nu
`select set_config('request.jwt.claims', '', false); select zeus_fasgrind_svep(); select zeus_beteendevakt_kor()`.
Det matchar262:s schemaläggning, medan original230 saknar sista anropet.
Kommandot **lästes**, aldrig kördes eller ändrades av denna kontroll.
Inga claims sattes för att läsa ägarskyddade data.

Aktuella normaliserade vyhashar, endast som avlästa fingeravtryck
(`md5(pg_get_viewdef(oid,true))`, ingen originalparitet påstås):
cell_ekonomi `f5c7c9df48b26288714c52b9b83bcfb3`,
roadmap `beb891bd4971ab78cfe6de03bd650923`,
fasgrind_status `442b93d0b6b3c9b515153a04ac786993`.

## Historiska spår och återstående luckor

DDL-loggen återlästes med `drift_marke like '230 Tobias ja%'`:
**37 händelser**, alla `2026-11-06 12:32:53.597244+00`,
alla `utanfor_flodet=true`. Kommandotyperna är ALTER TABLE, CREATE FUNCTION,
CREATE TRIGGER, CREATE VIEW och DROP TRIGGER. Det är inte ett kvitto på DML
eller att varje sats i originalfilen slutfördes.

Sökning i schema_migrations efter namn med230, statements med230-markören
eller originalets CREATE OR REPLACE för zeus_steg_auto_max gav **noll rader**.
En extern installationslogg kan finnas utan att denna kontroll hittat den.

Följande är fortsatt okänt och hindrar helfils-/historikklassning:

- originalets lagrade SQL, transaktionsproveniens och fullständiga satskedja,
- effekten av installationsanropet `zeus_byggplan_klar_backfill()`, dess före-/efterdata
  och event; dessa privata planrader har inte lästs eller ändrats,
- DO-blocket som omskriver215:s självtest och hela kedjan av senare vy-/constraintändringar,
- full ärvd ACL-/ägarkedja och faktisk senaste körning av cron-jobbet.

230 förblir **provisorisk, ej klassificerad**. Ingen historikrad skrivs,
inget larm stängs och ingen äldre SQL återinstalleras. Inga
applikationsfunktioner eller självtester körs i produktion. Budget, nycklar,
scheman och produktion är oförändrade. Chatt/anslutnings-/CI-kostnad är okänd;
inga betalda Zeus-modellprov startade.

## SHA256 över aktuella funktionskroppar

Varje värde matchar den identifierade källversionen i kroppstabellen ovan.

| Signatur | SHA256 över aktuell prosrc |
|---|---|
| `zeus_ar_egen_cell(uuid)` | `6da80c9d3a331ca95108077c036a6999d2ee6950175412c0ec42fdc27f6bf9e8` |
| `zeus_board_projects_cell_slug_guard()` | `02a99ae698433d39e522afff4b0ecc13add2a5546f403b173cdce2fe5dc8bc1c` |
| `zeus_byggorder_plan_klar()` | `d6d1276e61c12499baa7663d5ab39f7122f360d138af69537695521d7e74f38f` |
| `zeus_byggplan_ar_klar(uuid)` | `a91e0590166681bf519ee31c15927ff90ee66d42534b3a0cacd36b9dda32308e` |
| `zeus_byggplan_gallande(uuid)` | `6f75b7c5439ca09e1d356ada4a032ed507d6241aca2df9c186d45fead590fb30` |
| `zeus_byggplan_klar_backfill()` | `08a38805b64f8322c9563935df9a193e88743f75e3b51e393334417b40bd7c5b` |
| `zeus_byggplan_markera_klar(uuid)` | `7bd9e3ccfa8a3bc51b6f7947a0f4e8a4a284073d29c8e47a78464cfdae88be34` |
| `zeus_byggplan_planera()` | `975e9dc24a83d86271aab4c75db1c39ab9b5645b72e3a4e624d4f1b28e5476eb` |
| `zeus_byggplan_planeringsmal(uuid)` | `647b796adc6a38b282596dcb480227953b65394d3b82e67425fdaa4573d5b141` |
| `zeus_byggplan_ur_uppdrag()` | `e4292ba4a85d813c90a9c6558d7f07aa6a7b98c26f13bfac1cab44055877f98c` |
| `zeus_fasgrind_svep()` | `38a0841b8f4b2456332e1868bb5f1d1b4a25bd314ebe59aa7d8ff92a5efd2a04` |
| `zeus_nasta_plan_hinder(uuid)` | `9b4ee26cd91ba9bb2b6648df28ffea5929b14c574d718ed96d92d1a612277481` |
| `zeus_nasta_plan_lagg(uuid,text)` | `472ce94eb6fcc2ecbe2442e97e56f255e975a05b151b871ee77525bbb1aac92f` |
| `zeus_projekt_bygg_guard()` | `15ede387d1c81522330da09539bedf307c48fa937aab02b3219b23bc3313e402` |
| `zeus_projekt_bygg_tillatet(uuid)` | `31a9d759e243a10a185a79ebcb372beafb5a3f958a1a6a587e9d0d443aafc5e8` |
| `zeus_projekt_puls()` | `e561a715bc21fefa063301b492c5f409772e30d43cb8e51b7621f24fddd24ab6` |
| `zeus_projekt_tidslinje(uuid)` | `404163c973dfcafd4a3e6144c8c8fb4f1c711bf7b3674bb5ed94fb33faca593f` |
| `zeus_selftest_nasta_steg_230()` | `04b8f576aa27ed1fcd8726fc6e782845896d872b435768f61441b714a660d1c1` |
| `zeus_sjalvandring_angra(bigint)` | `87ea7d3d160038e37d20be5ccbe5cd222c05c618b441e227dd2eca67a50ab597` |
| `zeus_steg_auto_max()` | `0e47b9ea67027ed581251739f37d3f8f7a70bf9fd319207b4cbffe3590a5ce12` |
| `zeus_steg_auto(uuid)` | `73be8e3154db744ee3221ed6c2711c14f767f33305b84612517b3d048efc14ce` |
| `zeus_steg_begar(uuid)` | `7c8e5ca864c288fd9fa020bce55b830a113d185f9566b2ae3d11dddd16f1142e` |
| `zeus_steg_verkstall(uuid)` | `b5fd0d03390a08fa4386827a7b8ad6b16a3157037af4fd323306710f636d577e` |
| `zeus_stoppvakt()` | `49110e1d7f6992d1e843f7b1f2d14c865c44e8a94ff4850d562c99a40f8c3c78` |
