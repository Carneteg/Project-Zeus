# Överlämningar: öppna punkter

Det här är öppna punkter som någon måste göra något åt. Det är ingen logg: en
punkt tas bort när den är klar. Allt som är avslutat ligger i
`docs/overlamningar/arkiv/`, och historiken finns i git.

**Gällande roller: Tobias beslut 2026-11-07 16:38.** Codex är permanent samordnare och byggare.
Claude får endast avgränsade oberoende läsgranskningar, inga stående bygg-, merge- eller driftuppdrag.
Aktuell kö, ansvar och nästa steg finns i [zeus/LAGE.md](zeus/LAGE.md), med GitHub main och databasen
som källor till faktiskt läge. Beslutet ersätter äldre tillfälliga rollbeskrivningar från 2026-10-30,
2026-11-04 och 2026-11-05; deras historiska arbetsordning ger inga nya uppdrag.
Codex kan tilldela andra modeller avgränsade uppdrag först när MODELLRUTT/SAMORDNING:s anrops-,
pris-, budget-/reservations- och kvittenskrav är uppfyllda. En skrivägare per fil; Codex godkänner
aldrig slutligt en PR som Codex byggt. Faktisk oberoende ACK på exakt head och grön CI krävs.
Ägarreserverad merge, SQL, deployment och inställningsändring följer samma särskilda grindar som tidigare.

**`README.md` läses först och uppdateras i samma PR** när ändringen påverkar vad
som körs, vad som finns eller hur man startar det (Tobias 2026-10-30).

## Regler (Tobias 2026-10-18, rolljusterade 2026-10-30 och 2026-11-04)

1. **Det som körs är det som ligger på main.**
   - Kommandobryggan publiceras bara från main, av Vercel
     (`https://project-zeus-sites-admin.vercel.app`), aldrig från en gren eller
     en öppen PR.
   - Workern kör main.
   - Migrationer i drift står i `supabase/migrations/STATUS.json`.
2. **Överlämningar skrivs här**, inte bara i chatten: vem, vad, och vad den
   andra ska göra. En oberoende läsgranskare lämnar däremot sitt passkvitto och faktisk ACK/NACK
   med exakt head på PR:en utan att ändra filer.
3. **En punkt som rör någon annans arbete skrivs här eller på PR:en**, och
   svaret antecknas innan PR:en slås ihop. Byggaren i en byggorder äger de
   filer ordern rör — en skrivare per fil. Codex samordnar och kan bygga, men lämnar aldrig
   slut-ACK på sitt eget arbete. Claude läsgranskar exakt head utan filändringar. Codex äger
   `docs/plan/KOORDINERING-2026-11-04.md` och den här filen.
4. **Före "klart" kontrolleras driftstatus**: `zeus_driftstatus()`, workerns
   faktiska commit och migrationerna. Kör workern inte main är leveransen inte
   klar.
5. **Allt går till main via PR.** main är skyddad: PR krävs, grenen ska vara
   uppdaterad och fyra kontroller ska vara gröna (Kommandobryggans
   klienttester; Kontrakt, Sites, databas och worker; Migrationer och
   självtester; Växeln). Administratörer kan inte kringgå skyddet, och force
   push och radering är avstängda. GitHub kräver inget godkännande, så
   den oberoende granskarens faktiska ACK på exakt head skrivs här eller på PR:en.

## Äldre öppna punkter — verifiera mot LAGE.md före åtgärd

Tabellen nedan är äldre överlämningsunderlag, inte nya uppdrag eller bevis på dagens status.
Kontrollera aktuell main, LAGE.md och PR:ens faktiska tillstånd; återuppta inte avslutade jobb.

| Punkt | Läge |
|---|---|
| Fördelaren (180, #337–#342) | i drift i skuggläge till 2026-11-27; scheman: fördelning och boardens beslut den 1:a, utfall måndagar. Ger 0 kr tills ett projekt är öppet |
| Städning som tar bort innehåll | kräver ägarens ja per post; listan står i `README.md` |
| PR #434 (projektmottagning) | Godkänd av koordinatorn 2026-11-04 (docs-only); väntar på ägarmerge |
| Koordinering 2026-11-04 (denna PR) | Ägarbeslut om rollbyte + arbetspaket WP-1..WP-6 + aktiveringspaket i `docs/plan/KOORDINERING-2026-11-04.md`. Ägaren: merga, slå på `sjalvbygge.pa`, aktivera Zeus-cellen (B1), kontrollera växelns nycklar per leverantör |
| WP-1 (BO-ZEUS-03→04, molnexekvering) | Startar när aktiveringspaketet är gjort; orderspec och fas A-belägg i koordineringsdokumentet |
| Migration 237 (projektimport och baslinje) | Draft-PR #560 från `claude/237-projektimport`. Innehåller `cloud/github_app.py` (C-listan): merge kräver Tobias. Efter merge och drift importeras Mingle och Aurefold med `docs/projekt/import/mingle.import.json` och `aurefold.import.json`. Importen kräver ägarens riktiga session (`zeus_agarens_session()`, PostgREST som i Kommandobryggan; falska claims i direkt SQL nekas), eller en migration med driftmarkören `zeus.drift_ja` utan claims (en orsak på 10–200 tecken, som loggas ordagrant), och då börjar projektet i fasen Validering (Bygge sätts bara av ägaren, 057/230). Importen loggar vägen, `application_name` och `session_user`. Rapporterna blir version 1 och en fråga var i beslutskön; Tobias svarar Proceed eller Adjust där, aldrig via SQL. Platstaket blir 8 med 237 (Tobias 2026-11-05). Polymorphics godkända plan och ordrar körs vidare; nästa plan kräver Proceed. Byggordrar i ett importerat repo körs inte förrän byggvägen får en egen importväg (240): molnets urval (`zeus_moln_nasta_bygge`) och återställningen av kod (`zeus_aterstall_kontroll`) tar aldrig en rad med `importerad`, och därför kan även ett importerat repo i `projekt.github_org` aldrig byggas. Importen tar bara repon vars ägare är Carneteg eller `projekt.github_org` (`zeus_projekt_import_repo_giltigt`; 186:s `zeus_projekt_repo_giltigt` oförändrad); provisioneringen nekar fork, arkiverat repo och fel ägare. Läsdjup `standard`/`djup` (`zeus_projekt_underlag_djup`, importens `djup`; Polymorphic sätts till djup). Ett läshinder (t.ex. 404 när appen Zeus byggare inte är installerad på repot; Polymorphic-planen f96c2350 2026-11-06 fick 404 för att `fetch_url` läser utan inloggning) ger orsak i klartext och en fråga i beslutskön (`projekt_las_hinder`). Baslinjen kräver `admin_sida` och `klass` A/B per gapsteg (B gatar inget i 237; det kommer med canvas PR 2). Kunddataspärren för DeepSeek/MiMo är borttagen ur 237 så att 241 inte återkallas. Spärren "läs hela rapporten före Proceed" finns bara i Kommandobryggan (`41-beslut.js`, `svaraBeslut`/`beslutRapportLast`); databasen godtar Ja utan läskvitto. Det är ett medvetet godtaget klientskydd (Qodo #560, High): bara ägaren kan svara, så en förbigång är ägarens eget RPC-anrop. Ett läshinder som ägaren sagt Nej till frågas inte igen medan samma hinder står kvar. Öppet: är appen installerad på Carneteg/Mingle och Carneteg/Aurefold, och kostnaden för en djup analys (cirka 150k tokens). 240 ska ta bort spärren i 237:s kopior, och innan dess måste BK-B-kategorierna och `publicering_vid_merge` spärras i databasen. 237 bygger på 230 (ad0a749): baslinjen ligger i 230:s `zeus_nasta_plan_hinder`, och `zeus_byggplan_planera` och `zeus_byggplan_planeringsmal` ändras inte |

## Beslut 2026-11-04

- **Rollbyte till Kimi som koordinator** (se rubriken ovan). Ersätter
  2026-10-30-beslutet om Claude som enda byggare; övriga delar av
  2026-10-30-ordningen (Codex/ChatGPT tar inga pass) står kvar.
- **WP-0, rensning av öppna PR:ar:** #309 stängd (passerad — 191 i drift
  täcker samma search_path-fix), #324 stängd (passerad — 197–212 byggde
  molnbygget; fas A-beläggen bevarade i WP-1), #299 stängd (codex-draft;
  ämnet täcks av 203/197 i drift), #434 godkänd för merge.
- **Migration 213 utredd:** numret hoppades över — det finns ingen
  `213_*.sql` i repot och 213 står inte i driftordning (212 → 214). Ingen
  migration saknas i drift; punkten är stängd.
- **Raderna om migration 212 och uppgiftsundantaget 2026-11-03 är borttagna**
  ur punkttabellen: 212 är mergad och i drift sedan 2026-11-03
  (`zeus_selftest_parallelbygge` 8/8, kvitto i `docs/reviews/`,
  STATUS.json `i_drift`). Historiken finns i git.

## Beslut 2026-10-30

- **Kains okända kostnader är avstämda** (Tobias: "ta förslagen"). Avstämningen gjordes med `zeus_uppdrag_reservation_avstam` som ägaren:
  - `69b3bab6`: 0 kr, eftersom provet stoppades före modellanropet. Uppdraget är avfärdat ur felkön.
  - `7f1a466a`: 1 kr.
  - `f7cf491d`: 10 kr.

  Inga reservationer med okänd kostnad finns kvar, och felkön är tom.
- **Budgetvaktens Kain-undantag från 154 byggs inte** (Tobias: "stryk Kain-villkoret"). Kain pensionerades 2026-10-27 och lägger inga nya uppdrag. Fyndet i `docs/reviews/MIGRATION-178-DRIFT-20261030.md` är därmed stängt. Kommer Kain tillbaka tas det upp på nytt.
- PR #308, #311, #331 och #334 är mergade och har tagits bort ur tabellen ovan.

## Historik

Allt före 2026-10-30 ligger ordagrant i
`docs/overlamningar/arkiv/2026-10-30.md`. Nya avslutade punkter flyttas dit i
samma PR som de stängs.
