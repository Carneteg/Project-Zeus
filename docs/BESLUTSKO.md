# Beslutskön (183)

Tobias 2026-10-30: "här vill jag kunna ta beslut i zeus". Frågor till ägaren ställs i Zeus, inte bara i chatten
eller som en länk till GitHub.

Från 2026-11-05 får kön bara frågor i BK-B och BK-C ([zeus/AUTONOMI.md](zeus/AUTONOMI.md)). Ett beslut i BK-A, till
exempel merge eller drift av en icke-destruktiv ändring, loggas i stället och kan ångras. Tills 232 är i drift får
Claude verkställa en sådan fråga utan Tobias svar och stänger den med motiveringen "Zeus beslutade".

## Veckopunkt 2, 8–15 november: förslag utan ändrad beslutsklassning

Den förberedda snäva C-listan i [AUTONOMI](zeus/AUTONOMI.md) och
`scripts/merge_vakt.py:c_listforslag` är **inaktiv**. Gamla C-listan och nuvarande
databasklassning gäller; inga köfrågor stängs, omklassas eller verkställs av förslaget.
Ordinarie migrationer och workflows blir alltså inte BK-A genom denna dokumentation.

Före en separat ägarbeslutad aktivering måste #645 vara verifierat i drift med
`zeus_leveranskvitto`, credentialseparation och skydd för alla mergevägar, även admin/bypass.
Den befintliga efterhandsrapporten från mergevakten eller en ensam native-review-läsning
räcker inte. Nyckelförbudet kvarstår; inga nya App-/signerar-/credentialvägar byggs här.

Nycklar/hemligheter, nödstopp, totaltak, destruktiv SQL, RLS/auth, grindkod och mergevakt
förblir mänskliga beslut även i förslaget. Ett tekniskt hinder får inte döljas genom en
påhittad granskning eller ett svar från koordinatorn. Gemini granskar exakt fullständig head
enligt veckomandatet; samtliga checks/statuses ska vara gröna. C-listan och alla
produktionsmigrationer väntar på Tobias. De äldre daterade rolltexterna nedan ger inget
undantag från veckofrysen eller återgång till Claude.

## Ställa en fråga (Claude, agenter)

```sql
select zeus_agarbeslut_skapa(
  'merge_pr',                                   -- merge_pr, drift_migration eller ovrigt
  'Merga beslutskön (#351)',                    -- rubrik, 3–200 tecken
  'Vad det är och varför, på vanlig svenska.',  -- förklaring, 10–4 000 tecken
  'Vad som händer vid ja.',
  'Vad som händer vid nej.',
  351,                                          -- PR-nummer (krävs för merge_pr)
  null,                                         -- migration '183' (krävs för drift_migration)
  null,                                         -- kostnad i kronor om det kostar något
  'claude');
```

Bara exekveraren och SQL (Claude) kan ställa frågor. En PR eller migration har högst en öppen fråga åt gången.

**Från 253 når bara affärsbeslut och ägaråtgärder kön.** Varje ny fråga klassas i databasen (`zeus_beslut_klass`,
reglerna i `zeus_beslut_regel`); en teknisk fråga blir ett ärende i `zeus_arende` i stället, se "Bara affärsbeslut och
ägaråtgärder (253)" nedan. En fråga i fri text utan kategori som inte nämner budget, pengar, publicering, kunder,
avtal, personuppgifter, juridik, riktning, nyckel, inloggning, konto eller mandat, och som inte har en kostnad
(`kostnad_sek` > 0 är alltid ett affärsbeslut), blir ett utredningsärende. Ange
därför kategorin med `zeus_agarbeslut_skapa_v2` (nyckeln `kategori`, till exempel `budget_over_mandat`, `riktning`,
`publicering`, `nyckel` eller `mandat`) när frågan verkligen är ett beslut för Tobias.

## Svaret

Tobias svarar Ja eller Nej med en valfri kommentar i Kommandobryggan, överst i Vad väntar på dig
(`zeus_agarbeslut_svara`, bara ägaren, en gång).

- **merge_pr:** ett ja startar `.github/workflows/zeus-agarbeslut.yml` direkt (pg_net och Vault-token
  `zeus_github_dispatch`, samma som molnstarten 172), igen när CI-workflowet Kontrakt blir klart, och på
  schema var 15:e minut som reserv.
  `scripts/agarbeslut_verkstall.py` squash-mergar med exakt head när alla check runs är gröna och PR:en är clean.
  En gren som ligger efter main uppdateras av Claude (en push med workflowets token startar inte CI).
  Konflikt eller 72 timmar utan grön CI ger `misslyckad`.
- **drift_migration och ovrigt:** ett schemalagt molnpass (Claude, varje timme) läser frågor med svaret ja och
  verkställer. En migration körs enligt driftflödet: mergad fil, torrkörning med återställning,
  `apply_migration` med filens exakta text, självtest, lagrad md5 = filens, advisors och kvitto-PR. Passet
  skriver resultatet med `zeus_agarbeslut_verkstall(id, 'verkstalld' | 'misslyckad', text)`. Faller ett steg
  stoppar passet där och skriver `misslyckad` med orsaken; inget körs vidare utan en ny fråga.
- **qodo-pilot (225, docs/specs/MODELLROLLER.md):** efter fem tagna platser (avslutade körningar av
  `zeus-qodo-tester.yml` där jobbet `plats` lyckades, även om resten misslyckades) vägrar workflowet att köra.
  Koordinatorn lägger då en fråga (ovrigt) med pilotens utfall: tester per order, vad granskaren fångade tack vare
  dem och kostnaden. Ett ja betyder fortsatt drift i en egen PR; ett nej att
  jobbet tas bort. Piloten mergar aldrig och godkänner aldrig.
- **modellbudget (201, verkställs från 222):** ett ja på "Budgeten räcker inte för Del N" verkställs med
  `zeus_byggorder_budget_hoj(order, belopp, beslut)`. Beloppet är det ägaren skriver i kommentaren, annars den
  billigaste prognosen i frågan avrundad uppåt till hela kronor. Funktionen nekar mer än `bygge.order_max_sek`
  (100 kr), mer än cellens återstående byggbudget, en order som inte är planerad och ett ja för en annan order,
  och verkställer ja:et i samma transaktion. Nekas höjningen skriver passet `misslyckad` med spärrens text.
  Har ägaren redan svarat på en modellbudget-fråga för en order släpper 222 inte in en ny fråga för samma order
  förrän budgeten har höjts (händelsen `modellbudget_fraga_undertryckt` loggas).
- **Merge (Tobias 2026-11-05):** "jag skall inte behöva göra detta, utan det skall du kunna verifiera och merga".
  Claude verifierar och mergar själv enligt villkoren för BK-A i [zeus/AUTONOMI.md](zeus/AUTONOMI.md): grön CI på
  exakt head, ACK från en oberoende granskare från en annan leverantör än byggaren, ingen träff i skyddsreglerna F36
  och ingen fil i C-listan. Ingen `merge_pr`-fråga ställs för en sådan PR. En PR med en fil i C-listan är BK-C och
  går till kön som förut.
- **tidsestimat (207, från 224):** en del i en godkänd byggplan frågar inte om tiden när den väntade tiden är
  högst `bygge.tid_auto_max_min` (30 min) och kostnaden ryms i orderns budget; ägarens ja till planen täcker
  tiden (händelsen `byggorder_tid_auto`). Längre tid, eller gränsen 0, ger frågan "väntar på ditt ja till
  tiden" som förut.
- **budget för en byggorder (229):** Zeus höjer själv en orders budget när förbedömningen eller modellvalet ser att
  modellen inte ryms (bristen gånger 1,2), inom planens återstående byggbudget, månadstaken och 500 kr per körning.
  Höjningen loggas i `zeus_sjalvandring` (vad `budget`) och ångras med `zeus_sjalvandring_angra`. Då ställs ingen
  fråga om modellbudget eller "Budgeten räcker inte", och väntande sådana frågor blir inaktuella ("Zeus höjde
  budgeten"). Ryms höjningen inte frågar Zeus som förut. Ägaren höjer själv med
  `zeus_byggorder_hoj_budget(order, budget, motivering)`; ett uppdrag i felkön körs då igen och en order som
  stoppades på budget hämtas igen.
  Ordrar i felkön som stoppades på budget löser stoppvakten själv (klass A): Zeus höjer med beloppet ur stoppets
  egen prognos, inom samma ramar, och kör uppdraget igen (`felko_kor_igen`, aktor `zeus`); ingen fråga om felkön
  ställs. Ett avfärdat uppdrag hämtar bara ägaren. Svepet startar om samma order högst en gång per dygn och bara om den förra höjningen ledde till
  ett nytt försök; modellvalet och förbedömningen får höja igen före det första försöket. Efter en ångrad höjning
  höjer Zeus inte samma order samma dygn.

## Arbetsläget

Arbetsläget i Kommandobryggan läser kön live: en PR med en väntande fråga står som väntar på dig, ett ja som
verkställs visas som sådant, och en fråga utan PR (t.ex. en migration) står under Stoppat tills du beslutar.
Synken av PR:erna (`scripts/arbetslage_synk.py`) körs när Kontrakt eller beslutskön blir klar.

Ett nej verkställs aldrig. En väntande fråga vars PR mergas eller stängs på annat sätt blir `inaktuell`.

## Larm utanför flödet (217)

Tobias 2026-11-03: "Ja till larmet (migration 217)… lägg till i larmet att merges som inte går via verkställaren
också ger en fråga i kön". Två vakter lägger en fråga i kön när drift eller main ändras förbi kön:

- **`ddl_vakt`** (händelsetriggern `zeus_ddl_vakt`): en schemaändring i drift som inte kommer från
  driftflödet, t.ex. från SQL-editorn. Driftflödet är `application_name` `mgmt-api` (`apply_migration`) **och**
  markören `zeus.drift_ja`: migrationstexten börjar med
  `select set_config('zeus.drift_ja', 'NNN <var ägarens ja finns>', true);`. Management API utan markören
  räknas som utanför flödet (216 kördes så 2026-11-03 18:31). md5-kontrollen i driftflödet jämför då de
  lagrade satserna med markörraden plus filen. Rubrik "Schemaändring utanför driftflödet", högst en fråga per
  databassession och tio minuter. Varje ändring står i `zeus_ddl_logg` (med `drift_marke`). Larmet är en
  snubbeltråd, inte ett lås: den som känner till markören kan sätta den.
- **`merge_vakt`** (`zeus_merge_vakt`, pg_cron var tionde minut, rapporter från
  `.github/workflows/zeus-merge-vakt.yml`): en merge till main utan en fråga `merge_pr` för PR:en med status
  `verkstalld`, rubrik "Merge utanför verkställaren: PR #N", och en push till main utan PR. Från 2026-11-05 förväntas
  larmet vid varje BK-A-merge som Claude gör ([zeus/AUTONOMI.md](zeus/AUTONOMI.md)). Det kvitteras med "Zeus beslutade"
  tills migration 246 är i drift.
- **BK-A-merge utan fråga (246, Tobias 2026-11-06: "yes, build 246"):** `scripts/merge_vakt.py` prövar, bara genom att
  läsa i GitHub, om mergen var en BK-A-merge och skickar bedömningen med (`zeus_merge_rapportera(sha, pr, merged_by,
  p_auto)`, bara service_role). Databasen prövar den igen. Alla villkor ska hålla: pushen är PR:ens merge-commit och bevisat
  en squash (en förälder, en annan commit än PR:ens head, rubriken slutar med ` (#N)` som i GitHubs squash; med
  flera commits hör föräldern inte till PR:en, med en commit skiljer sig PR:ens commitmeddelande från
  merge-commitens, eftersom en rebase-merge behåller det; räcker bevisen inte blir det ingen auto); alla check runs och commit-statusar på PR:ens head är gröna (success, neutral, skipped), minst en check run
  är success och ingen väntar; ingen ändrad fil står i C-listan i [zeus/AUTONOMI.md](zeus/AUTONOMI.md), och varje
  ändring under `supabase/migrations/` eller `supabase/functions/` räknas som en fil i C-listan, utom en ändring av
  exakt `supabase/migrations/STATUS.json` som inte är en flytt till eller från en annan fil (så att ett kvitto med
  `STATUS.json`, `docs/reviews/` och kartan kan vara BK-A; beslut 2026-11-06 i granskningen av #578); PR:en ändrar inte mergevakten själv (skriptet, `.github/`, migrationerna 217 och 246);
  och en kommentar eller review på PR:en från ägaren, en medlem eller en medarbetare, skriven och senast ändrad före mergen
  (`updated_at`), har en egen rad utanför kodblock (inramade och indragna med fyra blanksteg eller tabb) och utanför
  HTML-kommentarer (`<!-- -->`) exakt

  `Oberoende granskning: ACK <hela head-sha:n, 40 tecken>`

  för PR:ens slutliga head, utan en rad `Oberoende granskning: NACK <samma sha>`. En review med begärda ändringar eller
  som avfärdats räknas inte som ACK. Den som mergar skriver ACK-raden på PR:en innan mergen, med den oberoende
  granskarens utfall. En sådan merge ger ingen fråga; den loggas i `zeus_sjalvandring` (`vad` `merge`, nyckel
  `merge:pr:N`, bedömningen i `bevis`) och ångras med en revert-PR. Allt annat ger frågan som förut, också när en del
  av bedömningen inte gick att göra. Varför en merge inte räknades som BK-A står i `zeus_merge_rapport.auto_bevis`
  (`skal`, `c_lista`, `egen_kod`). Workflowet kör skriptet från commiten före pushen (`github.event.before`), så en
  ändring av mergevakten bedöms aldrig av sin egen nya kod. Går den commiten inte att hämta (till exempel efter en
  force-push) körs skriptet från den nya commiten med `--utan-auto`: mergen rapporteras ändå, alltid utan auto, och
  frågan ställs.

  **Kvarstående risk:** alla agenter (byggare, granskare och den som mergar) kommenterar i dag med ägarens
  GitHub-konto. Att granskaren är oberoende och från en annan leverantör än byggaren kan därför inte kontrolleras av
  mergevakten; ACK-raden är en överenskommelse som den som mergar intygar. Den som kan kommentera som ägaren kan skriva
  en ACK-rad. Det som kontrolleras är rad, head-sha, tid före mergen, CI, squash och C-listan. Granskningen av #578
  (Qodo) pekade på samma sak: med det delade ägarkontot kan oberoendet bakom ACK-raden inte verifieras automatiskt.
  Det är den accepterade arkitekturen tills ägaren beslutar något annat (till exempel ett eget konto eller en
  GitHub App för granskaren); skriptet försöker inte lösa det.

  **Kvarstående risk 2:** GitHub kör workflowet från den mergade commiten, medan skriptet hämtas från commiten före
  pushen. En PR som samtidigt ändrar `.github/workflows/zeus-merge-vakt.yml` och `scripts/merge_vakt.py` kan därför
  fortfarande få sin egen nya kod att bedöma sig själv (samma risk som före 246). Båda står i C-listan och ska mergas
  av Tobias; mergevakten kan inte själv utesluta det.

Båda är **informationsfrågor** (typ `ovrigt`, som `stoppvakt`): ja = känt och godkänt i efterhand, nej = Claude
utreder och föreslår en återställning. Timpasset får inte verkställa något för dem. Vid ja skriver passet bara
`zeus_agarbeslut_verkstall(id, 'verkstalld', 'Känt och godkänt i efterhand.')`. Vid nej utreder Claude vem som
gjorde ändringen och vad den påverkar och ställer en ny fråga om en återställning. Inget återställs, mergas eller
körs i drift utan ett nytt ja på den frågan.

Larmet stoppar ingenting och kan inte låsa ute den som har postgres eller ägarens GitHub-konto. Det gör
ändringen synlig i kön i efterhand.

**Från 253 ger larmen inga frågor** utan incidentärenden i `zeus_arende` (se nästa avsnitt). Ja- och nejsvaren ovan
gäller frågor som ställdes före 253.

## Bara affärsbeslut och ägaråtgärder (253)

Tobias godkände planen 2026-11-06: kön får bara affärsbeslut (budget över mandatet, det vill säga över det gemensamma månadstaket som sedan 252 är det
enda penningtaket, eller ett projekt utan byggbudget i mandatet; takt-larmet; riktning, publicering, människor,
pengar och kategorierna i BK-B och BK-C) och verkliga ägaråtgärder (nycklar, inloggningar, konton, mandatändringar,
nödstoppet, ägarens ja till merge och drift av något i C-listan). Allt tekniskt blir arbete eller incidenter som Zeus
själv hanterar och loggar.

- **Routningen.** Triggern `zeus_agarbeslut_routning` prövar varje ny fråga (status `vantar`), oavsett vilken funktion
  som lägger in den. En teknisk fråga läggs inte i kön: den blir ett ärende (`arbete`, `incident` eller `info`), och
  ett nytt ärende loggas i `zeus_sjalvandring` (`vad` `arende`). Okänd klass blir ett utredningsärende, aldrig en
  fråga. Den som behöver ärendets id läser `zeus_beslut_senaste_arende()` i samma transaktion (insert ... returning
  ger ingen rad). Övergångar: `merge_pr` och `drift_migration` ligger kvar som ägaråtgärder tills verkställaren
  inom mandat finns, och godkännandet av en byggplan ("godkänn byggplan" eller "godkänn plan" var som helst i
  rubriken) är ett affärsbeslut tills 231 är i drift. En fråga med `kostnad_sek` > 0 blir aldrig ett ärende.
- **Återupptagning.** Stoppvaktens felkö och stillastående, granskningens "Byggorder stoppad", förbedömningen och
  körningstaket körs igen bara när Tobias svarar (triggrar som `zeus_stoppvakt_svar` reagerar på vantar -> ja/nej),
  och inget verkställer ett ärende ännu. De ligger därför kvar i kön som ägaråtgärder (kategori `aterupptagning`).
  Moln-PR:en efter 253 flyttar dem till ärenden i samma ändring som verkställaren för ärenden.
- **Ärendena.** `zeus_arende` har klass, källa, signatur, ansvarig, nästa åtgärd, försök och länkar till order,
  uppdrag, PR och migration. Samma händelse igen (samma källa och signatur) uppdaterar det öppna ärendet i stället för
  att ge en ny rad. Zeus och Claude uppdaterar med `zeus_arende_uppdatera` (service_role). Tobias läser dem; vyn i
  Kommandobryggan kommer i en egen PR.
- **Mandatet.** `zeus_mandat` är rutinmandatet ur BK-A (merge, icke-destruktiv migration, edge-deploy, omstart och
  modellbyte, inom det gemensamma månadstaket, det enda penningtaket sedan 252, med kontrollerna i AUTONOMI.md). Bara Tobias ändrar det, från sin egen
  session (`zeus_mandat_satt`, med en rad i `zeus_mandat_logg`). En ändring av mandatet är BK-C.
- **Leveranskvittot.** `zeus_leveranskvitto` binder repo (bara Carneteg/Project-Zeus), PR, exakt head, byggarens och granskarens leverantör och modell
  (olika leverantörer), CI på samma sha, policyversion och mandat. Det skrivs bara av verkställaren med service-nyckeln
  (`zeus_leveranskvitto_registrera`), aldrig ur en GitHub-kommentar, och ersätter ACK-raden som oberoendebevis. En ny
  head kräver ett nytt kvitto. Kvittot gäller bara merge; det finns inget kvitto för en migration (mergevakten räknar
  varje migrationsfil som C-listan, så ett sådant kvitto vore alltid fel).
- **Mergevakten.** En merge vars mergade sha har ett kvitto (grön CI, ingen fil i C-listan, giltigt mandat) loggas,
  om mergevaktens egen bedömning från GitHub (`auto_bevis`) inte motsäger kvittot (tom C-lista, samma head).
  En C-listad merge som verkställaren gjorde efter Tobias ja och 246:s BK-A-merge är som förut. Allt annat blir ett
  incidentärende.
- **DDL-vakten.** En körning vars markör namnger en migration godtas från vilket program som helst, också
  SQL-editorn, när Tobias har svarat ja (sparat svar) på en fråga `drift_migration` för migrationen de senaste 24
  timmarna och frågan har status `ja` nu. Ett ja gäller en körning: när frågan är verkställd, inaktuell eller
  misslyckad godtas den inte längre. Markören:
  `select set_config('zeus.drift_ja', 'NNN <var underlaget finns>', true);`. Utan underlag blir det
  ett incidentärende, ett per migration (utan markör ett per databassession). För en C-listad migration: ställ frågan
  `drift_migration` och låt Tobias svara ja i kön före driften.
- **Historiken.** Gamla larmfrågor och tekniska frågor som var obesvarade eller besvarade ja men inte verkställda
  fick status `omklassificerad` med skälet "teknisk händelse, utredd/loggad enligt mandat 253". Tobias svar står kvar
  i kolumnen `svar`, som bara sparas när han själv svarar och aldrig ändras; inget ja har hittats på. Väntande
  återupptagningsfrågor (se ovan) står kvar i kön, och en omklassificerad fråga med en stoppvaktsrad får ärendet i
  `zeus_stoppvakt.arende_id`.
- **Projektimporten (237).** Baslinjen (Proceed/Adjust) är ett affärsbeslut, ett gapsteg som är Tobias och ett
  importhinder (installera appen, välj repo eller läsdjup, ladda upp underlag) är ägaråtgärder. De känns igen på
  bunten och står i kön, eftersom 237:s triggrar verkställer svaret.
- **Ägarens session.** `zeus_agarens_session()` kräver PostgREST (`session_user` authenticator) och är densamma som i
  237; ägarens claims i direkt SQL räknas inte.
- **Mandatets omfång.** Bara `alla` stöds; `lista` avvisas av `zeus_mandat_satt` tills kvittot bär ett projekt.
