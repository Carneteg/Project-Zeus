# Migration 241: skrivskyddad komponentparitet, 2026-11-09

**Veckopunkt 5, befintliga PR #660. Klassning: provisorisk, ej klassificerad.**
Denna läskontroll är ett delbevis. Den är inte en migrationsinstallation, en omkörning av
självtest, en Supabase-gren eller en ersättning för det föreskrivna driftflödet.

## Källa och metod

Kontrollerat cirka **2026-11-09 00:30 UTC / 01:30 svensk tid** med befintlig Supabase-anslutning.
Gitkälla: main `3efbfd2d0a38e5c85bde8609213371917fe34c9d`,
`supabase/migrations/241_deepseek_mimo_utan_sparr.sql`, 1063 rader.
Filens SHA256: `0953a4a7cb24bada38e3c60c8d51eb9e09c79423b43a598c5f92435d7916caac`.

Sex CREATE OR REPLACE-kroppar lästes ur källfilens dollarciterade text. MD5 över
dessa UTF-8-kroppar jämfördes med `md5(pg_proc.prosrc)` i produktion. Även
SHA256 och byteantal kontrollerades och matchade på samtliga sex. Språk,
volatilitet, definer/owner/search_path och effektiva EXECUTE-rättigheter lästes ur
katalogerna. Inga av de jämförda applikationsfunktionerna, självtester eller ändringssatser kördes.
Inga ägarclaims sattes, nyckelvärden hämtades eller privata RPC:er anropades.

Detta hashmått är **funktionskroppen**, inte `pg_get_functiondef` och inte hela
migrationsfilen. De olika hashmåtten får inte jämföras som samma sak.

## Sex aktuella kroppshashar matchar originalet

| Signatur | MD5 för både källkropp och aktuell prosrc | Byte-identisk | Observerad deklaration |
|---|---|---|---|
| `zeus_kunddata_anteckning_241(text,text)` | `28c473c78eb74d856c9b5f05bd331864` | Ja | plpgsql; invoker; i |
| `zeus_modell_anropbar_cell(uuid,text,text)` | `22cb5eed4e2cd24f4a0bd978c07960e2` | Ja | sql; definer; s |
| `zeus_modell_valbar_cell(uuid,text,text,text)` | `f363eb39ecdefe573753aa0bac53af12` | Ja | sql; definer; s |
| `zeus_selftest_nya_leverantorer_225()` | `5b6c7c044a067f1bfe35ffc8fcda5c68` | Ja | plpgsql; invoker; v |
| `zeus_selftest_personuppgifter_228()` | `9865a7a103eb4824fdd7b19545855479` | Ja | plpgsql; invoker; v |
| `zeus_selftest_utan_sparr_241()` | `c8861acbebc318216a72bab055e27436` | Ja | plpgsql; invoker; v |


Ytterligare jämförelse av SHA256 och byteantal (samma källkropp och aktuell prosrc):

| Funktion | SHA256 för båda | Byte för båda |
|---|---|---:|
| `zeus_kunddata_anteckning_241` | `af757bba113bcc96eba80ec54ab92eb0936b17ffdf59b2ec14685c0e6f72cb0f` | 673 |
| `zeus_modell_anropbar_cell` | `a011210c12f1658b8ec70eeb896b67e32834a461229a7007982247eed24e5bed` | 104 |
| `zeus_modell_valbar_cell` | `bf25ed4175ee7f3a2e5d3ce991afe4f4eaa15af2dc9dc299e1719379132c1ebc` | 111 |
| `zeus_selftest_nya_leverantorer_225` | `593a4cc4afabaea7b241836ea4a7550f946f0ada47b09473318f5cf8078cd990` | 8922 |
| `zeus_selftest_personuppgifter_228` | `19d5dca492887a656f6f99abdceda3fd9e95860a054caf7d7471a8241305739f` | 39374 |
| `zeus_selftest_utan_sparr_241` | `87157c70fb82a3a4269664da9d65d19b1541ed06985880ab29aa017f0579e293` | 15429 |

Volatilitet `i` betyder immutable, `s` stable och `v` volatile.
Alla sex deklarationers språk, volatilitet och definer/ invoker stämmer med
källfilen. Alla ägs nu av postgres. Anteckningshjälparen har tom search_path;
övriga fem har public, som respektive deklaration föreskriver.

**Aktuella ACL:** PUBLIC, anon och authenticated saknar EXECUTE på samtliga sex.
Även service_role saknar EXECUTE på anteckningshjälparen och de tre självtesterna.
De två cellfunktionerna har service_role EXECUTE. Original241 återkallar inte
den rollen från just dessa två funktioner; deras tidigare/defaulta rättighetskedja
rekonstrueras inte av denna kontroll. Aktuellt ägarskap och revoke-eftervillkor
bevisar inte historiska ägare eller hela den ärvda ACL-kedjan.

## Avlästa datapostvillkor

| Del i original241 | Observation nu | Bevisets gräns |
|---|---|---|
| DeepSeek och MiMo tillåtna för personuppgifter | Båda flaggor true; beslutsnotering finns, gammal kunddataspärrnotering saknas och nyckelförbud finns | Aktuell efterbild; inga historiska ändrade radantal eller före-värden |
| Modellförmågans notering | Båda berörda modellrader har241-noteringen | Bevisar inte vilken transaktion som skrev noteringarna |
| Gammal arbetsytecheck | zeus_workspaces_kunddata_check saknas | Aktuellt katalogläge, inte hela ALTER-historiken |
| Tillåtna leverantörer | Alla fem icke-tomma arbetsytor tillåter DeepSeek och MiMo | Ingen historisk append-ordning rekonstruerad |
| Tom arbetsyta | Noll sådana rader finns nu | Originalets tom-lista-fall är inte observerat här |
| Datakategori | agent_tasks.datakategori finns kvar | Claim-/dispatch-beteendet kördes inte |

Originalets projekturval, oförändrade routingordning och EU-/las-stor-skydd behöver
dessutom stämmas av mot hela beroendekedjan och den kopplade Edge-versionen.
De delegerade vanliga modellfunktionerna är separata beroenden. Denna kontroll
kör inga riktiga anrop eller prov som ändrar arbetsytor för att fylla luckorna.

## Historiska spår och vad som fortfarande saknas

DDL-loggen återlästes: **7 händelser**, samtliga
`2026-11-06 13:00:41.71325+00`, markör som börjar `241 Tobias ja`,
samtliga `utanfor_flodet=true`. DDL-vakten är inte ett kvitto på varje DML-sats.

Skiftlägesokänslig sökning i `supabase_migrations.schema_migrations` efter namn med241 eller
statements som innehåller det unika namnet `zeus_kunddata_anteckning_241` gav
**noll rader**. Detta är det avlästa registret; en extern, ännu ej hittad
installationslogg kan fortfarande finnas.

Följande återstår före klassning av hela larmet:

- betrodd original-SQL/transaktionsproveniens och avstämning av samtliga satser,
- historiska dataeffekter och relationen till senare definitioner/ändringar,
- full ärvd ACL-/ägarkedja och kopplad runtime-/routingparitet.

**Slutsats:** aktuell komponentparitet är starkare belagd än tidigare, men
etiketten bekräftad bokföringslucka kan fortfarande inte härledas.
Ingen schema_migrations-rad läggs till, inget larm stängs och ingen äldre SQL
återinstalleras. Budget, nycklar och produktion är oförändrade. Kostnad för
chatt/anslutning/CI okänd; inga modell-API-prov startade.

