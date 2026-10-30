# Egen idé från en fil (110/111)

Tobias 2026-10-18 om formuläret "Egen idé": "det här bökigt, jag vill kunna
ladda upp en fil och så görs analysen".

## Flöde

1. **Kommandobryggan.**
   - Tobias väljer en fil (txt, md, pdf eller docx, högst 10 MB) eller
     klistrar in text, som blir en .txt-fil.
   - En valfri anteckning (högst 500 tecken) kan följa med.
   - Sidan laddar upp filen till den privata bucketen `zeus-ideunderlag` på
     `<uuid>/<städat-filnamn>` och anropar sedan `zeus_ide_underlag_skicka`.
2. **Databasen.** Funktionen `zeus_ide_underlag_skicka` gör följande:
   - kontrollerar ägaren, nödstoppet, sökvägen, att filen finns, filtypen mot
     filändelsen, storleken och dygnets tak (`ide.underlag_per_dygn`,
     standard 5, 0 stänger);
   - sparar metadata i `zeus_ide_underlag`;
   - skapar ett uppdrag `[TEXTLÄGE] [IDÉUNDERLAG] <underlag-id> …`.
   - Målet bär aldrig filens namn, innehåll eller anteckning.
3. **Workern.** `las_underlag` i `worker_v1_2.py` gör följande:
   - hämtar filen med workerns egen nyckel;
   - läser ut texten:
     - txt/md: UTF-8, med cp1252 som reserv;
     - docx: med standardbiblioteket; en DTD nekas;
     - pdf: med `pypdf`.
   - kapar texten vid 60 000 tecken;
   - lägger texten efter målet, inom staket och märkt som data och aldrig
     instruktioner.
   - Går filen inte att läsa misslyckas uppdraget med en fast orsak, utan
     modellanrop.
4. **Agenten** fyller idékortet ur underlaget och egen sökning på webben.
   - Hittar den belägg lämnar den in kortet med `idea_submit`. Idén får
     `kalla = tobias`, räknas inte mot `ide.per_vecka` och kopplas till
     underlaget.
   - Hittar den inte belägg anropar den `idea_incomplete` med fältnamnen som
     saknas och (sedan 182) ett utkast per saknat fält: det den fann, med
     källa, och gissningar märkta ANTAGANDE. Utkasten syns bara för ägaren
     och är aldrig belägg.
   - Tobias klickar **Komplettera** på underlaget (2026-10-30). Rutan har en
     rubrik per saknat fält med Zeus utkast under. Svaren blir ett nytt
     underlag med anteckningen `[KOMPLETTERAR:<id>]`, och agenten läser då
     originalet och kompletteringen som ett underlag och gör om analysen.
5. **Analysen.** Idén går samma väg som alla andra: rådets skills, Domaren,
   The board och Tobias beslut.
   - Kortkravet (`zeus_ide_kort_fel`) är oförändrat. Det blir ingen idé utan
     belagd efterfrågan med url.

## Lägen i `zeus_ide_underlag_status`

| lage | Betyder |
|---|---|
| analyseras | uppdraget väntar eller pågår |
| ide_skapad | idén finns; `ide_id` pekar på den i `zeus_ide_status` |
| ofullstandigt | `saknas` listar fälten utan belägg; ladda upp en kompletterad fil |
| misslyckad | filen gick inte att läsa, eller uppdraget avbröts |
| utan_ide | uppdraget avslutades utan idé och utan rapport |

## Gränser och integritet

- **Bucketen** är privat.
  - Ägaren får ladda upp och läsa.
  - Workern läser med sin nyckel.
  - Ingen får ändra eller ta bort via API:t.
- **Tabellen** `zeus_ide_underlag` skrivs bara av databasens funktioner. Den
  har en vakt och RLS bara för ägaren, och ett underlag tas aldrig bort.
- **Märkningen `[IDÉUNDERLAG]`** sätts bara av databasen
  (`zeus_uppdrag_ideunderlag_guard`).
- **Ingen läser innehållet utom Zeus agent.** Claude och ChatGPT läser aldrig
  filernas innehåll eller anteckningen. Kontroller i drift använder bara
  metadata: läge, typ, storlek och om en idé skapades.
- **Ingen automatisk radering.** Filer finns kvar i bucketen. Radering kräver
  en egen plan enligt SQL-villkoret.

## Kontrakt för Kommandobryggan

- `contracts/storage/zeus-ideunderlag.json`: bucket, sökvägsmönster, typer
  och storlek.
  - Sätt `contentType` uttryckligen efter filändelsen.
  - Använd `upsert: false`.
  - Städa filnamnet till a–z, A–Z, 0–9, `.`, `-` och `_`. Storage nekar å,
    ä, ö och mellanslag.
- `contracts/rpc/zeus_ide_underlag_skicka.args.schema.json` och
  `.response.schema.json`.
- `contracts/views/zeus_ide_underlag_status.row.schema.json`.
- `contracts/installningar.json`: `ide.underlag_per_dygn` (`att_bygga`).
- Det manuella formuläret ("Fyll i själv") ligger kvar.

## Tester

- **`zeus_selftest_ide_fran_fil` (111), sex fall:**
  - ägarens underlag ger ett uppdrag utan innehåll;
  - nekanden (annan användare, okänd fil, sökväg, typ, storlek, anteckning,
    tak);
  - idén blir Tobias och startar rådet;
  - `ofullstandigt` sparar bara fältnamn;
  - vakterna;
  - bucket, policyer och rättigheter.
- **`tests/test_ideunderlag.py`:**
  - textutläsning per typ;
  - staket mot instruktioner i filen;
  - uppdraget får filen och båda verktygen;
  - ingen filtext i resultat, logg eller utskrift;
  - en oläsbar fil ger inget modellanrop.
- **`tests/test_contracts.py`, klassen `Ideunderlaget`:** bucket, gränser,
  typer och sökväg är samma i kontraktet och i 110. Där finns också den nya
  kontrollen av buckets i Kommandobryggan.

## Aktivering

1. Koden ligger på main.
   - `pypdf` är ett nytt beroende. Självuppdateringen spärrar då med avsikt
     (`code_update_blocked: dependencies_changed`). Tobias kör `update.bat`
     en gång på datorn; därefter uppdaterar workern sig själv igen.
     Före det kör workern den gamla koden, och ett underlag läses inte
     (2026-10-18: två docx-underlag misslyckades så).
   - Utan 110 finns inga `[IDÉUNDERLAG]`-uppdrag, och allt går som förut.
2. **Klart 2026-10-18 efter Tobias go.** 110 och 111 är i drift
   (20261018113137 och 20261018113331). Vägen dit var:
   1. läskontroll;
   2. torrkörning som avslutades med ett undantag, där policyerna på
      `storage.objects` gick att skapa;
   3. `apply_migration` för 110 och sedan 111;
   4. självtester och `get_advisors`.

   Resultat:
   - `zeus_selftest_ide_fran_fil` 6/6, `ideer` 6/6, `rattigheter` 65/65,
     `installningar` 19/19;
   - bucketen är privat med 10 MB, fyra filtyper och två policyer;
   - inga nya kategorier i advisors.

   `zeus_selftest_github_bevakning` var 1/2 redan före 110: testet slår i
   dagens riktiga tak `ide.github_per_dag`.
3. ChatGPT bygger uppladdningsytan enligt kontraktet.
4. Det första riktiga provet gör Tobias med en egen idéfil.
