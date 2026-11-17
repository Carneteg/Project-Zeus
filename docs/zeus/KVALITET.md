# Riskbaserad kvalitetsmodell

Ägarbeslut [#681](https://github.com/Carneteg/Project-Zeus/issues/681), 9 november 2026. Gäller Project-Zeus och projekt som Zeus utvecklar. Ersätter generellt obligatoriskt oberoende AI-ACK i äldre instruktioner, samordningsregler och granskningsrutiner. AI-granskning är frivillig. Otillgänglig granskare är ingen blockerare. Intern verifiering får användas och får aldrig kallas oberoende.

## Kvalitetsrisk och mandat är separata

| Kvalitetsrisk | Minsta bevis på exakt kodversion |
|---|---|
| Låg | Grön CI och relevanta tester |
| Medel | Dessutom funktionstester och kodanalys |
| Hög | Dessutom säkerhetstester, negativa tester och dokumenterad risk |
| Kritisk | Dessutom isolerad provning, fungerande återställningsväg och uttryckligt ägarbeslut före verkställighet |

Osäkerhet höjer klassen. Kvalitetsklass ersätter aldrig mandatklass A–D, BK eller den aktiva C-listan. En verifierad låg risk kan fortfarande kräva ägarbeslut enligt mandatet. Kritisk risk får inte automatiskt godkännas som BK-A. Kvalitetsberedskap får däremot öppna en konkret ägarfråga före svaret; svar krävs vid verkställigheten.

## Oförändrade stopp

Röd CI, blockerande High/Critical, fel kodversion, skyddade filer, branch protection, budget/reservation, secrets, RLS/auth, idempotens, nödstopp, försöksgränser och ägargrindar består. Saknat eller osäkert testbevis är inte grönt. Ett tidigare AI-fynd försvinner inte för att AI-ACK inte längre krävs. Modellen ändrar inte mandat eller säkerhetspolicy genom sin egen exekvering. Detta särskilda ägarbeslut ger rätt att förbereda policyändringen via PR; det ger ingen produktionsfullmakt för skyddade resurser.

## Beviskontrakt

`scripts/kvalitet.py` och den framåtriktade migrationen 274 validerar `681-v1`: exakt head, separat kvalitetsrisk, strikt booleska testutfall, dokumenterad risk och inga blockerande fynd. Producenten läser verkliga GitHub Actions-resultat från rätt app och head. PR-text, modellutlåtanden eller en sträng med ordet true är inga testbevis. Inget nytt ACK skapas av intern verifiering.

De fyra befintliga kodjobben ska vara gröna. Det separata kvalitetsjobbet tillför statisk kodanalys och negativa grindprov för medel/hög risk. Generell CI är inte bevis för att en faktisk Supabase-gren eller rollback har provats: automatproducenten lämnar dessa fält falska. Kritiska ändringar väntar på de verkliga isolerings- och återställningsbevisen. Modellen auktoriserar inget externt steg.

## Införande och återställning

Ändringen införs stegvis. M1-kartläggningen finns i `docs/reviews/AI-ACK-INVENTERING-681-2026-11-09.md`. Första kodsteget ersätter AI-ACK i mergevakt och Cockpit med kvalitetsbevis och förbereder DB274; modellvals-/worker-/kravbindningskedjorna behöver motsvarande beviskontrakt innan M3 kan räknas helt klar. Gamla migrationer och historiska rapporter ändras inte. Samordning sker i #670/#143; inga konkurrerande migrationsnummer.

Ingen automatisk merge, aktivering, produktionsmigration eller budgethöjning följer av denna policyändring. Supabase-gren → test → rollback-torrkörning → gällande ägar-/driftflöde kvarstår. Före DB274 fungerar inte nya kvalitetskvitton som ersättning för gamla DB-grindar; det ska redovisas som införandearbete, aldrig som saknad AI-review. Återställning före drift är att stänga/revertera PR:en. Efter godkänd drift återställs exakt föregående funktionsdefinitioner via separat versionsbunden återställningsmigration och ordinarie driftgrind; inga review-/leveranshistoriker skrivs om.

## Samordning och rapportering

Från 2026-11-17 samordnar Claude Code, och granskarens GODKÄNN krävs före merge enligt [`AGENTS.md`](../../AGENTS.md) ("Gällande ordning från 2026-11-17") och [`AUTONOMI.md`](AUTONOMI.md) ("Merge som BK-A"); meningen "Codex samordnar" som stod här är historik. En skrivägare per fil. Redovisa vilka modeller som faktiskt arbetat, exakt commit, tester och kostnad som faktisk/reserverad/uppskattad/okänd. Separat AI-review får beställas för verkligt behov, inom budget, men inte bli en dold generell leveransspärr. Redovisa byggt, testat, mergat, driftsatt och verifierat var för sig. Återanvänd giltiga ägarbeslut och bevara deras head/scope och nej-svar.

## Intern verifiering i befintlig leveransbindning

Migration275 och cloud/intern_verifiering.py förbereder en intern verifieringsmetod i befintligt kvittoregister. Historiska AI-utlåtanden bevaras. Interna kvitton har oberoende=false, inga AI-modellfält och fullständig task-/claim-/SHA-/krav-/filbindning. Alla normativa kriterier och ärvda fynd måste mappas till faktiskt körda gröna prov. Ingen modell får ange p_godkand. Den explicita workeradaptern är testad utan modell; automatisk plan-/provmatning och kritisk ägarkvittokälla är fortfarande separata acceptanskrav. Se [275-protokollet](../reviews/INTERN-VERIFIERING-275-2026-11-09.md).

## Valfri granskare vid byggstart

Kandidat276 tar bort granskarberoende i modellval, stoppvakt och molnexport. Byggarbehörighet och alla övriga startvillkor består. Utan kriteriebevis stannar leveransen i verifieringsarbete; ingen underkänd AI-post, ny rättningsorder eller automatisk merge skapas. Se [276-protokollet](../reviews/GRANSKARE-VALFRI-276-2026-11-09.md).
