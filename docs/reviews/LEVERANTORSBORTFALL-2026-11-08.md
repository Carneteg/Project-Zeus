# Leverantörsbortfall och rotorsak 1 — 2026-11-08

Codex är byggare och samordnare. Tobias direkta uppdrag gäller före den äldre byggkön:
en rotorsak per PR, nästa steg byggs först när föregående är bevisat i drift.
Detta underlag är en daterad kontroll, inte en grön drift- eller saldostämpel.

## Verifierat urval före rättning

Kontrollen gjordes cirka 01:44 svensk tid (00:44 UTC). Tabellen visades för Tobias före kodändring.
Källor: aktiva `zeus_secrets`-metadata och enbart existens av motsvarande Vault-post,
`zeus_workspaces`, `zeus_providers`, `zeus_routing`, aktiva API-priser samt den faktiskt
hämtade driftsatta Växeln v20. Inga nyckelvärden, dekrypterade hemligheter eller Vault-id:n hämtades.

| Leverantör | Vault-kopplad aktiv nyckel: projekt / zeus | Verifierad förklaring till bortfall i projektets bygge |
|---|---|---|
| Anthropic | Ja / Ja | API-kandidater finns. Claude Code-abonnemang är en separat väg, inte en API-kandidat. |
| Moonshot | Ja / Ja | API-kandidater finns för koda-liten och koda-stor. |
| DeepSeek | Nej / Ja | Projekt saknar nyckelkoppling; adapter, API-pris och koda-liten-rutt finns. |
| Xiaomi MiMo | Nej / Ja | Projekt saknar nyckelkoppling; adapter, API-pris och koda-stor/granska-rutt finns. |
| Gemini AI Studio | Nej / Ja | Projekt saknar nyckelkoppling; adapter, API-pris och kodrutter finns. Jules-abonnemang är inte en API-prissatt kandidat. |
| Gemini Vertex EU | Ja / Ja | Saknar koda/granska-rutt; används i andra klasser, bland annat klassa och las-stor. |
| Mistral | Nej / Ja | Projekt saknar nyckelkoppling. Även utan det saknas koda/granska-rutt; klassa/sammanfatta/skriva finns. |
| OpenAI | Nej / Ja | Projekt saknar nyckelkoppling. Därtill är Sol/Astra inte verktygskompatibla i v20:s Chat Completions; Luna finns i den uttryckliga listan. |
| DeepInfra | Nej / Ja | Projekt saknar nyckelkoppling och v20 saknar adapter; API-pris och kodrutter räcker inte. |
| Nebius | Nej / Ja | Projekt saknar nyckelkoppling och v20 saknar adapter; API-pris och kodrutter räcker inte. |
| Jev | Nej / Ja | Projekt saknar nyckelkoppling; endast typat_beslut, ingen byggklass. |

Alla elva leverantörer är aktiva och tillåtna i båda arbetsytorna. Aktiva API-priser finns för samtliga;
priskontrollerna är daterade 11 oktober–6 november och bevisar inte aktuella saldon. Befintliga nyckelrader
har lagrat status `fungerar`, men de är inte nytestade. Giltighet nu, krediter och aktuell budget/reservation
är därför **okända**, inte 0 kr eller felfria. Tabellen anger observerade filter, inte att varje kandidat
klarar alla budget- och mandatgrindar. Molnmiljöns miljövariabler är inte Zeus Vault.

Mistrals historiska nyckelfel verifierades i 23 loggrader för `projekt`/`klassa`,
6 november 13:03:45–7 november 07:13:41 UTC. Nyckeln finns i `zeus`, inte `projekt`.
Befintlig ägaråtgärd är **Zeus → Växeln → Mistral → Kopiera till arbetsyta → Projekt**.
Det kopplar befintlig Vault-post utan att nyckeln klistras in i chatten. Kreditpåfyllning gör inte kopplingen.
Ingen nyckelkoppling eller rutt ändras i denna PR; detta är underlag för steg 3.

## Rotorsak 1 / befintlig PR #642 och migration 266

- **Hypotes:** utredarens databasval tar en OpenAI-modell som den driftsatta verktygsadaptern avvisar.
- **Loggbevis:** run 42408105234, jobb 128510106630, 7 november 19:51:18 UTC:
  `växeln HTTP 409 ingen_modell: ingen modell i klassen skriva är tillgänglig för arbetsytan zeus`, försök 2/2.
  Denna loggrad visar felet men identifierar ensam inte den låsta modellen. Att varje 409 har samma orsak är inte bevisat.
- **Kodbevis:** 261:s `zeus_utredning_anropbar` saknar verktygskompatibilitetsfilter;
  v20:s `OPENAI_CHAT_VERKTYG` innehåller bara `gpt-6-luna`. Migration 266 saknas i driftens migrationslista.
- **Avgränsad fix:** filtrera ut inkompatibla verktygsmodeller innan valet. Behåll övriga pris-, nyckel-,
  adapter-, workspace- och rättighetsgrindar. Ingen Responses-adapter, reservkedjeändring eller repoåtkomst ingår.
- **Reproduktion:** hela SQL-urvalet med endast OpenAI tillgänglig måste välja Luna i stället för Sol;
  om Luna saknas ska urvalet inte släppa igenom Sol. Motsvarande mutationsprov kopplar bort grinden.
- **Regression:** explicit SQL/TypeScript-likhet i ordinarie CI, åtta SQL-självtester, idempotens,
  fyra SQL-mutationer inklusive null/coalesce och separata mutationer av de två faktiska källfilerna.
  Ensidigt Sol-tillägg i respektive källa har verifierats göra det nya likhetsprovet rött.
- **Oberoende granskning:** Claudes NACK 6710747651 på bbc4ff1 innehöll just det saknade
  likhetskontraktet. Senare remote-head ccee6016 hade redan en första paritetsrättning;
  den bevaras i historiken och ersätts i den avgränsade diffen av det separata provet.
  En ny begäran är aldrig en ACK; ny exakt head måste granskas igen.

Originalkod och senare förbättringar från bbc4ff1 respektive hämtade ccee6016 bevaras i git-historiken och lokalt under
`work/root7-bbc4ff1/`, `work/root7-preserved-bbc4ff1.patch` och `work/root7-updates-ccee601.patch`. Den tas ur #642 för en separat rotorsak 7.
Den stoppade lokala grenen `codex/utredning-tool-compatible-model` ändras inte och får ingen PR.

## Prov och återstående driftgrindar

Lokalt verifierat före slutlig push: hela Python-sviten 934 tester (9 skipped),
nytt paritetsprov 5/5 och två verkliga källfilsmutationer fångade. SQL-självtestet
266 har gett 8/8 i lokal Postgres 16. Hela databassvitens slutresultat och exakt
head/CI dokumenteras i PR #642:s passkvitto efter körning.
Den ordinarie CI:n upptäcker det nya Python-provet med `unittest discover -s tests`.
Lokal Postgres 16 använder Supabase-stubbar och ersätter aldrig en riktig Supabase-gren.

1. Supabase-gren från faktisk produktion, med kostnadsbekräftelse och gröna prov. Första försöket
   skapade **ingen** gren: serverns bekräftelse löpte ut efter två minuter; beloppet är okänt.
   Vid ny läskontroll 01:43 UTC fanns en annan gren, `test-266-complete-replay` /
   `hdxpkhocjmsncqdbizwn`, skapad 01:39 UTC med `MIGRATIONS_FAILED` och pågående historiska
   test_restore-migrationer. Codex har inte skapat eller skrivit i den. Ansvar, kostnadsmandat,
   avsedd head och slutkvitto är begärda på #642 (6715767652); ingen dubblett eller överlappande skrivning startas.
2. Faktisk Claude ACK på exakt head och fyra gröna obligatoriska CI-jobb.
3. Tobias uttryckliga mergebeslut. Först efter merge får det granskade huvudets fil tas till produktionsflödet.
4. Torrkörning som rullas tillbaka enligt `docs/zeus/DRIFT.md`, därefter separat Tobias-ja till
   produktion registrerat i DRIFT_JA-flödet. Inget ja skrivs i denna PR.
5. Verifiera faktiskt modellval/avslutad utredning, lagrad migration, självtester och advisors-delta 0.
   Inga historiska incidenter återstartas automatiskt. En 2/2-utredning kräver särskild manuell prövning.

## Fördelning före / efter

24-timmarsfönstret lästes omkring 8 november 00:44 UTC ur `zeus_vaxel_log`:
333 `klar`-anrop: Anthropic 303 (91,0 %), Moonshot 20 (6,0 %), Vertex 10 (3,0 %).
Detta är **anrop, inte klara uppdrag eller färdiga leveranser**. Klassfördelning:
Anthropic koda-stor 48 / skriva 255, Moonshot koda-stor 20, Vertex klassa 10.
Dessutom OpenAI skriva 16 `fel` och 8 `hoppad`, Mistral klassa 10 `hoppad`,
Anthropic skriva 1 `osaker` och Moonshot koda-stor 4 `osaker`.
Inga nya larm/ärenden eller mätfunktioner byggs innan steg 1 är bevisat i drift.

**Efter:** inte uppmätt; ingen produktionsändring genomförd. Minst tre leverantörers färdiga
uppdrag under 24 timmar och ingen_modell nära noll är ännu inte bevisat.
Kostnad för nya betalda modelluppdrag: inga startade i detta pass; Codex/CI/grenkostnad okänd.
