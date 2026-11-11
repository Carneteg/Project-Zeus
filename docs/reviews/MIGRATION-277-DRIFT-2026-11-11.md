# SQL 277 i drift och ägarens tre merger — 2026-11-11

#723 är mergad `bd422691`, #697 `81968897` och #696 `c07687fd`, efter alla
gröna obligatoriska jobb på respektive sluthead. Ägarens order och
förtydligande **”ja, 696”** är kvitterade i #143/6782192279. #698/278 var
redan i drift och installerades inte om. SQL 282 omfattas inte.

277 är installerad i `zxxxmxrhvhxpvgqebqhb`, från exakt mergad main
`c07687fd7ce236edef5cfc675758088a3f7dba02`.

| Kontroll | Faktiskt utfall |
| --- | --- |
| Version/namn | `20261111000709 / 277_cockpit_mergebevis` |
| Godkänd käll-SHA256 | `43e6810c6419f14db99c535ee7540e984649858a0610ae0503bde7c58b932b79` |
| Lagrad körtext md5 | `cca04b48c35311dc250082da8befe134`, exakt en statement |
| Körtext SHA256 | `d942e80fb54c12bd7dc247bf6c896182ddd52c1da5d5a8307bacceffbf450e76` |
| Torrkörning / efterprov | 16/16 respektive 16/16; inga felrader |
| Sviter per prov | 272 2/2, 246 6/6, 274 6/6, 275 2/2 |
| Funktionskatalog efter rollback | Exakt föreversion efter torrkörning, exakt installerad version efter efterprov |
| Public-tabellrader efter rollback | Samtliga radshashar identiska; inga ändrade tabeller |
| Ägare/ACL | Tre befintliga funktioners metadata bevarade; två nya helpers postgres-only |
| Security-advisors | 20/0/157/1 före/efter, oförändrade faktiska fynd |
| Performance / health | 170→170 / 0→0, oförändrade faktiska fynd |
| DDL | 5/5 med egen 277-markör, 0 andra |

Alla 32 råa självtestrader med namn, ok och detalj, kataloghashar, fulla
funktionsmetadata, DDL-rader och advisorjämförelse finns i
[maskinkvittot](MIGRATION-277-DRIFT-2026-11-11.json).
Advisorjämförelsen bortser bara från observationstid, inte från fyndinnehåll.
Tabellradparitet omfattar inte sekvensräknare. Inga permanenta probehjälpare
eller testdata installerades. De separata 27 mutations-/ägartidsfallen
kördes tidigare i en isolerad Supabase-gren, aldrig mot produktion; den
oförändrade SQL-hashen binder det provet till denna installation.

Direkt Supabase MCP enligt dokumenterad driftväg användes eftersom
GitHub-anslutningen saknar workflow_dispatch och CLI-token är ogiltig.
Ingen Actions-installation eller ny automation påstås. Den lagrade körtexten
består av egen sanningsenlig driftmarkör, underhållsvakt, strikt kontroll av
föredefinitionerna/ACL och därefter oförändrad godkänd SQL. Båda ägarsvaren
lästes från hela DRIFT_JA-posten; parserns förkortade citatlogg användes
inte ensam. Markören binder 277, #143/6782192279 och exakt main.

Underhållsvakten kräver pausat moln och inga aktiva arbetare, molnbyggen
eller faktiskt claimade uppdrag, med lock_timeout 1 s och statement_timeout
90 s. Molnet var fortsatt false, budget 5000 och alla tre aktivitetsantal
0 vid slutkontrollen 00:07:47 UTC. Ingen modellprob eller historisk
Polymorphic-återstart gjordes.

253:s kända markerade incidentbrus skapade
`5c42bf85-dd5f-4735-b9fa-38b75252f962`; det bevarades med sitt faktiska
outside_flow-värde. Inget ägarsvar fabricerades för att tysta vakten.
#652:s verkliga nej och öppna historiska incident består. 277 friskförklarar
inte heller sin egen införandemerge retroaktivt.

## Återställning

[Versionsbundet återställningspaket](RECOVERY-277-2026-11-11.json), SHA256
`fda67ca8c8427c5c2fbcc09b3df3bb2ab6c3905d24a3241df73cda2be9a5f097`,
innehåller körtexten för att återställa produktionens tre faktiska
föredefinitioner med ägare/ACL och sedan ta bort de två nya privata
hjälparna. Kandidatens hash/metadata kontrolleras först, och föreversionen
verifieras efteråt. Migrationshistorik och verkliga ägarbeslut raderas inte.
Paketet är förberett och inte kört; separat versionsbundet produktionsmandat
och ordinarie driftgrindar krävs. Det tidigare verkliga isolerade
återställningsprovet är kvitterat i #696/6745049379.

## Kodleveranser och puls

#723:s CI-marginal 20→25 minuter är införd; inga tester eller produktionens
tidsgränser ändrades. #697 redovisar lästa kontroller utan att påstå
mergeklarhet, med oförändrat timschema och rättigheter. Dess sluthead
deb3968 har fyra gröna obligatoriska jobb i 42923910620, grön kvalitet och
60 riktade gröna prov. #696:s sluthead 6bcb729 har fyra gröna jobb i
42926385643, grön kvalitet och 256 riktade gröna prov. Full omvänd patch
för fem respektive femton nettofiler återställde respektive main byteexakt
i isolerade temporära kopior som därefter togs bort.

Vid detta kvittos skapande är en ny faktisk publicerad puls från #697 ännu
inte observerad. Senaste observerade schemalagda puls är 42913094031,
22:17 UTC från gamla main 73e2f66. Senare faktisk körning, head och
publicerat utfall följs och kvitteras i #143; en manuell kommentar räknas
inte som ett workflowresultat. Om schemat inte kör behöver Tobias starta
befintliga `zeus-koordinator.yml` på main och Codex verifierar utfallet.

Intern verifiering enligt #681. Alla Qodo-fynd, inklusive de två High om
saknat/framtida beslut, är konkret avstämda före merge i
[#696/6782821844](https://github.com/Carneteg/Project-Zeus/pull/696#issuecomment-6782821844).
Befintliga råd: [RLS utan policy](https://supabase.com/docs/guides/database/database-linter?lint=0008_rls_enabled_no_policy)
och [authenticated SECURITY DEFINER](https://supabase.com/docs/guides/database/database-linter?lint=0029_authenticated_security_definer_function_executable).
[Produktionskvitto #143](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-6782877044).
