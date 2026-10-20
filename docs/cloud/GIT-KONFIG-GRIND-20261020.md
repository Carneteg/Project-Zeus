# Git-konfiguration före molnagenten — 2026-10-20

Bas: `4fa2d1493778cad37e9af09091c0c0fa4a403e75`. Endast byggförberedelsens Git-konfiguration och regressioner ändras. Ingen SQL, provisionering, UI, workflow, driftaktivering eller betald modellkörning.

## Orsak och minsta rättning
#98:s oberoende review 6287042554/6287144775 pekade på kvarvarande testluckor. Egen körning av main:s nio befintliga agentbasprov var grön, men nya syntetiska regressioner visade:
- `config --local` missar `.git/config.worktree`, där Git senare kan läsa en credential helper.
- `url.*.insteadOf` och `pushInsteadOf` kan bära inloggning i nyckeln och ligger utanför de tidigare nekade namnklasserna.
- `remote get-url` utan `--all` kontrollerar bara första adressen; ytterligare adresser undgår grinden.

Rättningen nekar worktree-konfigurationsfil/extension och båda omskrivningstyperna, läser nyckelnamn med explicit `--no-includes` och granskar alla remote-adresser. Inga konfigurationsvärden fogas till felmeddelanden. Den konservativa regeln gäller färska molncheckouter, inte godtyckliga användararbetskopior.

## Verifiering
- Före rättning: main:s befintliga agentbasprov **9/9 gröna**; nya fall för worktree, omskrivning och extra remote fallerade (ingen BaseTransferError). Push-omskrivningen kördes även ensam och fallerade, så den kan inte bli falskt grön av en föregående produktkatalog.
- Efter rättning: `python3 -m unittest cloud.test_agent_base cloud.test_base_transfer -v` **27/27 gröna**, varav **18 agentbasprov** (nio nya metoder).
- Nya fall låser avvisning före `_harden`, att produktdestinationen inte skapats, att ursprunglig config är oförändrad och att syntetiskt privat värde inte finns i undantaget.
- Testar också dormant/symlinkad worktree-fil, extension utan fil, includeIf, SSL-nyckel/certifikat, cookieFile, URL-fråga och fragment. Giltig lokal pinnad fetch/worktree fungerar fortsatt.
- Verklig lokal Git 2.51.1; inga nätverksanrop eller riktiga hemligheter. Lokala fokuserade tester ersätter inte full CI, områdesreview eller driftacceptans.
- Full repo-/Postgres-/Edge-/UI-svit körs av PR-CI; lokal minikopia saknar beroenden och databasmotor. Ingen full lokal totalsvit påstås.

## Beständig prioriterad uppgiftstabell
| Prio | Ägare | Tillåtna filer | Bas / beroende | Acceptans / status | Nästa handling |
|---|---|---|---|---|---|
| P0 / första liveprov | Interaktiv Codex; Claude områdesreview | #101:s redan angivna scope; ingen skrivning härifrån | main4fa2d149; #101 head b496681c vid kontroll | Kravversion1 i ett projekt enligt #101, andra saknar krav; aktiveringsändring nekad utan uttryckligt ägarbeslut | Följ #101; inga alternativa aktiveringsvägar |
| P1 / Git-konfigurationsgrind | Detta Codexpass, ensam skribent | cloud/agent_base.py, cloud/test_agent_base.py samt append-only dokumentation | main4fa2d149; #98 redan mergad | 27/27 fokuserade gröna; PR-CI och Claude-review krävs | Granska exakt head; ingen merge från detta pass |
| P1 / oberoende kodreview | Separat faktiskt startad Codex-läsgranskare; Claude slutreview | Endast läsning; egna tillfälliga testkopior | Samma kodfiler / bas | Start kvitterad av agentverktyget; slutresultat redovisas separat | Återför reproducerbara fynd före merge; ingen självapproval |
| P1 / projektintegrationer | Claude DB/UI; Codex molnkoppling efter fryst kontrakt | Befintlig beständig behovspost/nyckelväg, inget parallellt SQLarbete | ACCEPTANSPROV-OBEMANNAD.md | Fullt saknad/fel/rätt-åtkomstprov och återupptagning är ännu inte kvitterat | Begär faktisk mottagnings-/körningskvittens; chattprenumeration/katalog är inte dispatch |
| P2 / full leverans och återstart | Codex samordnar, Claude oberoende granskar | Godkänt prov inom mandat/budget; bevisdokument | Alla ovan samt uttryckligt driftmandat | Ej genomfört i detta pass; preview ensam räcker inte | Alla låsta krav, avbrott/fence, integrationsbevis och faktisk kostnad |

## Handoff och avgränsning
Claude: granska aktuell PR-head, regressionerna och hela Git-grinden; kör full CI. Bevara båda sidors append-only-historik vid senare synk med #100/#101. Inga ändringar i aktiv provisionering/SQL/UI/rpc_http/workflow. Ingen mottagningskvittens eller arbete av Claude påstås här; ingen verifierad direkt anropsväg till Claude/Jev/TypeSafe användes.

Den separata Codex-läsgranskaren är en faktiskt startad kodreview, inte bevis på att Zeus kan växla modell i ett pågående bygge. Befintliga bygg-PR59–67 är inte öppna enligt GitHubinventeringen; äldre automationtext är historik.

## Passlogg, lärdom och körningsbevis
Detta pass har läst/skrivit privat GitHub och kört Git-regressioner utan Tobias dator, browser eller Claude-session. Återkommande tjänstens registrerade senaste körning var 2026-10-20T08:41:27.581004Z och enabled=true; ingen next_run_time returnerades. Detta bevisar en registrering, inte kontinuerlig drift. Denna kodleverans är separat konkret passbevis.

Kostnad: inga Zeus-modell- eller produktionsanrop gjorda. Utvecklingsplattformens kostnad är inte exponerad; inget uppmätt nollbelopp påstås.

Lärdom: kontrollera samtliga Git-konfigurationsscopes och remote-värden före agentbindning. Regressionsfall i samma loop måste isoleras så att en skapad destination från första felet inte råkar blockera nästa och dölja orsaken. Gör inga automatiska produktionssteg för att få ett prov grönt.

`EXECUTION_APPROVED=True` och `SPLIT_BUILD_READY=False` på kontrollerad main är oförändrade. Ingen `zeus_driftstatus()` har körts i detta pass; inget driftkvitto utfärdas.

## Faktiskt oberoende Codex-kvitto

Läsgranskare `review_git_guards` startades via agentverktyget och återkom utan blockerare. Egen körning: 18/18 agentbasprov gröna. Fyra minnesmutationer dödades av sviten: borttagen worktree-filspärr (2 fel), extensionsspärr (1), URLomskrivningsspärr (2) och borttaget --all (1). Återställd källa gav 18/18. Granskaren skrev inga käll-/GitHubfiler och gjorde inga externa anrop. Detta ersätter inte Claude-områdesreview.

SHA256 agent_base.py: `fb674a92aa6d3ed8fc5de2d54f4e36afe6d2c7828cb3bd5ada611fbae70c8f21`.
SHA256 test_agent_base.py: `fa8a0baa5d258a3260aa41f79ca5e541432ef2464b725cc25d7027e9dd745ae5`.
