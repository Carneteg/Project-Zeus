# Migration 143 — driftkvitto 2026-10-22

### Installation

| | |
|---|---|
| Projekt | zxxxmxrhvhxpvgqebqhb |
| Migration | `143_projekt_tillagg`, version `20261022105653` |
| Källa | `supabase/migrations/143_projekt_tillagg.sql` på main, mergad via #148 (head `5d7891bf715e11750de5778b7a840c0ab6beeb3f`, mergecommit `58c68fba48acf10c5433494ceb69287e951b56ea`), texten byte för byte |
| Textkontroll | md5 `8b65a47376bc841aa127fad32c4eb926` för den inbäddade texten; kontrollerad i databasen före `execute`, och `md5(statements[1])` i `supabase_migrations.schema_migrations` är samma värde |
| Väg | `143_steg2_drift.sql` (sha256 `d4c9ba438a3dd557086186e0f11eed5794e858023cd67b62cffb589daac645c4`) kördes genom en ansluten Supabase SQL-väg på Tobias uttryckliga beslut: exakt en faktisk exekvering, ett `DO`-block, migrationen och historikraden i samma transaktion. Ett tidigare lokalt hjälpsteg föll före något databasanrop. |

Claudes egen Supabase-anslutning i denna session kunde inte skicka 143: varje anrop som innehöll 143:s två `drop function`-rader (de pensionerade PC-signaturerna, kontraktet 7.3) avbröts efter 60 s utan att nå Postgres. Claude lämnade därför över färdiga filer; körningen gjordes sedan genom en annan ansluten SQL-väg enligt ovan. Inget av Claudes anrop körde 143; det enda Claude skrev i drift var mellanlagret (se sist). Drift var i övrigt oförändrad fram till körningen.

`created_by = 'sql-editor (Tobias), …'` i historikraden är metadata som var hårdkodad i filen, inte bevis för vilket gränssnitt eller vilken operatör som körde den.

### Före drift

- Torrkörning på en lokal spegel av drift (PostgreSQL 16, samma migrationsläge som drift före 143): `TORRKORNING_143_KLAR tillagg_fel=0 av 16 projektbygge_fel=0 rattigheter_fel=0 installningar_fel=0`, allt tillbakarullat.
- Samma filer prövades lokalt: drift-filen gav historikraden med rätt md5, självtester gröna och samma fingeravtryck.

### Efter drift (Claude, läsfrågor mot drift)

| Kontroll | Resultat |
|---|---|
| Självtester | `zeus_selftest_projekt_tillagg` 16/16, `zeus_selftest_projektbygge` 3/3, `zeus_selftest_granskning` 6/6, `zeus_selftest_projekt_produktkrav` 9/9, `zeus_selftest_rattigheter` 85/85, `zeus_selftest_installningar` 19/19 |
| Funktioner | Alla 46 signaturer (45 namn; `zeus_granskning_spara` har två) har `md5(pg_get_functiondef)` identisk med den lokala spegeln efter 143 |
| Kolumner | Fingeravtryck över 10 tabeller `243cf642ecb46ab74385896e180651e2`, samma som lokalt |
| Öppna projektuppdrag | Inget öppet projektuppdrag saknar kravversion |

Det sammanslagna funktionsfingeravtrycket skiljer sig mellan drift (PostgreSQL 17.6) och den lokala spegeln (16) enbart på grund av sorteringsordningen för signaturnamnen (`_intern` före `(` i drift). Jämfört per funktion är alla 46 identiska.

### Databasgranskaren (säkerhet), jämfört med kvittot för 145

- `rls_enabled_no_policy`: 4 → 5. Den nya är `zeus_projekt_leveransavstamning`. Den är avsiktligt utan policy och utan rättigheter för någon roll; den skrivs och läses bara av exekverarens `security definer`-funktioner (C2 #148 R4).
- `authenticated_security_definer_function_executable`: 72 → 78. De sex nya är ägarens RPC:er enligt kontraktet: `zeus_projekt_lagg_till`, `zeus_projekt_sammanslagning_begar/godkann/avvisa` (alla kräver `is_admin()`), och läsfunktionerna `zeus_projekt_tillagg_vantar/_vantar_pa` som ägarens vyer använder (`_vantar_pa` returnerar null för andra än ägaren och exekveraren).
- Inga andra nya fynd.

### Öppen risk: molnvägen är inte bunden till 143 (Codex P0-audit, #143 kommentar 6338657648)

Codex publicerade 10:34 UTC att 143 inte får installeras ensam: 134–137 (`zeus_moln_bygge_parkera/_hinder/_kontrollera/_avsluta`) och `cloud/molnbygge.py`/`cloud/rpc_http.py` känner inte till `zeus_projekt_kravbindning`. Claude läste inte den kommentaren före installationen 10:56 UTC. Ordningsfelet är Claudes.

Läge i drift vid kontroll 11:31 UTC:
- `zeus_moln_bygglagen` har 0 rader; inget molnbygge har någonsin körts.
- Båda byggworkflowerna startar bara med `workflow_dispatch` (Codex källaudit 2026-10-21); inget schema startar ett molnbygge.
- Ett väntande projektuppdrag (`bygg`, skapat 2026-10-21 07:15 UTC, ej claimat) har fått kravversion 1 av 143. PC-workern hanterar 143:s grindar; molnvägen gör det inte.
- Nödstoppet är av.

Konsekvens tills Codex bindningsmigration (efter 143) är i drift: **inget molnbygge får startas manuellt för projektuppdrag**. Molnvägen skulle annars kunna publicera utan den frysta kravtupeln. Inget i drift har ändrats för att stänga detta; det är ägarens beslut (paus av projektet eller nödstopp) eller Codex leverans.

### Inte gjort

Ingen budget, inget mandat, ingen flagga och ingen produktstart har ändrats. Moln- och publiceringsgrindarna (134–137) och handlern för `krav_sammanslagning` kopplas av Codex (kontraktet 9.1). Inget färdigt bygge följer av detta kvitto.

Mellanlagret `zeus_mellanlager.migrering_143` (ett avbrutet försök att skicka texten i delar, utan rättigheter för någon roll) finns kvar i drift tills Tobias bestämmer att det ska tas bort.
