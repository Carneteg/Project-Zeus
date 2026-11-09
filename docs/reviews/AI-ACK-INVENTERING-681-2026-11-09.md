# Inventering av aktiva AI granskningsspärrar

Ägarbeslut #681, M1. Bas: main `2bd7038d826e2489321dc5b997ef54835407cc50`, läst 9 november 2026. Historiska rapporter och installerade migrationsfiler ändras inte. Aktiv här betyder kod på main eller styrande instruktion; installation i produktion är ett separat bevis.

## Tekniska grindar

| Fil och funktion | Aktiv effekt och syfte | Risk och minsta ändring | Testbehov |
|---|---|---|---|
| `scripts/merge_vakt.py:bedom/ack`, `246_mergevakt_bk_a.sql:zeus_merge_rapportera` | Exakt AI-ACK krävs även efter grön CI för att slippa extra mergefråga. | Ersätt AI-ACK med versionsbunden kvalitetsverifiering i både producent och DB. Behåll squash, källbindning, C-lista, CI och självändringsskydd. | Utan ACK; NACK/säkerhetsfynd; röd CI; fel head; C-lista; felaktig bevisstruktur. |
| `scripts/cockpit_atgarder.py:review/evidence/apply_to_row`, `272_cockpit_atgarder.sql:zeus_cockpit_rapportera_272` | Endast Gemini på exakt head kan ge redo och ägarfråga; kvotstopp blockerar. | Separera frivillig granskning från deterministisk kvalitet. Behåll High/Critical, källfel, ägarja/nej, idempotens och headbindning. | Ingen AI; samtliga fyra kvalitetsklasser; redan lämnat ja/nej; ändrad head; läsfel; säkerhetsfynd. |
| `190_modellval_anropbar.sql:zeus_byggorder_valj_modell`, `229_byggorder_budget.sql:zeus_byggorder_valj_auto`, `226_utforska_forbedomning.sql:zeus_byggorder_byggare` | Kräver anropbar granskare från annan leverantör före bygge/modellval. | Granskare ska vara valfri; byggare, mandat, budget och anropbarhet består. Samordna mot #675 före framåtriktad migration. | Ingen granskare; samma leverantör; byggare saknas; otillräcklig budget; stopp/paus. |
| `206_projektpuls_stoppvakt.sql:zeus_stopp_orsak` | Saknad granskare räknas som stopporsak. | Avlägsna bara granskarvillkoret. Behåll byggare, försökstak och ägarstopp. | Saknad byggare stoppar; saknad frivillig reviewer stoppar inte. |
| `cloud/projektbygge.py:validate_fields`, `cloud/projektpr.py:kor/granska`, `cloud/molnbygge.py:parkera`, `worker_v1_2.py`, `granskning.py` | Obligatorisk separat modell och positivt modellutlåtande i bygg-/parkerings-/leveransvägar. | Ersätt med faktisk acceptans- och testverifiering per risk. Att bara sätta godkand=true eller stänga av kravs_granskning är otillåtet. | Riktiga acceptansfall, negativa fall, kostnadsavstämning, fel head, isolering och rollback. |
| `143_projekt_tillagg.sql:zeus_granskning_spara_intern` och leverans-/kravbindning; `101_stegkontroller.sql:zeus_leverans_kvittera` och dess bevarade `_087`-väg | Godkänd oberoende modellgranskning krävs för kravbindning/leverans. | Ny verifiering måste ersätta bevisrollen; historiska review-id och resultat får inte förfalskas. | Full kedja kravhash → diff → test → kvalitetskvitto → leverans; negativa leveransfall. |
| `253_beslutsrouting.sql:zeus_leveranskvitto_registrera/for_merge` | Oberoende leverantörer och faktiskt granskningsunderlag krävs i kvitto. | Bevara befintliga oberoendekvittons sanna betydelse; inför separat internt kvalitetskvitto. | Intern verifiering får aldrig redovisas som oberoende; mandat-/kostnads-/versionskontroller. |
| `.github/workflows/zeus-kimi-review.yml`, `scripts/kimi_review.py`, `pr-granskare`, Växelns `pr_review.ts` | Manuellt startbar, budgetbunden Kimi-granskning. Ingen generell obligatorisk GitHub-kontroll. | Pausa vidare arbete vars enda ändamål är obligatorisk granskare; behåll säkerhetsfel och avstängd standard. | Ingen automatisk modellstart, ingen ändrad budget/nyckel eller PR-ACK från modellverifiering. |

## Fördjupade leveransberoenden

Läsutredningen bekräftar också `134:zeus_moln_bygge_hinder`, `143:zeus_projekt_publicera_lage/zeus_projekt_frys_kravbindning/zeus_projekt_leverans_satt`, `261:zeus_byggorder_forbedomning_spara` och `190:zeus_byggorder_omval`. De binder granskarens resultat till commit, kravversion/hash eller modellval. Statusnamnet granskas och RPC-namn som slutar granskad är däremot inte i sig krav på en extern AI. Att bevara namnen är tillåtet; att förfalska review-id, oberoende eller godkand är inte det. Dessa aktiva leveransgrindar behöver egna deterministiska ersättningskvitton och regressionsprov innan full M3.

## GitHub och styrning

`GET branches/main`: protected=true, tre obligatoriska contexts med enforcement everyone: Kommandobryggans klienttester; Kontrakt, Sites, databas och worker; Migrationer och självtester. Repots fjärde Växeljobb kvarstår som kvalitetskrav. `GET rulesets` gav []. Administrationsendpointen för protection gav 403: ytterligare skyddsdetaljer är okända, inte avstängda. Inga inställningar ändras.

Aktiva textkrav finns i AGENTS.md, CLAUDE.md, docs/SAMARBETE.md (SAMORDNING-7/8, ORDER-4, MODELLRUTT-5, VAKT-1/2/5), docs/zeus/AUTONOMI.md, UPPDRAG.md, LAGE.md, docs/OVERLAMNING.md, docs/BESLUTSKO.md, docs/cloud/KONTEXT.md och agent-samordningens instruktioner. Ny daterad policy ska uttryckligen ersätta enbart generellt AI-ACK; historiska pass/reviewrapporter bevaras. Den länkade ChatGPT-sidan är äldre projektkontext; #681 är det senare särskilda ägarbeslutet.

## Öppna PR vid läsningen

| PR | Exakt head | Kodjobb | Separata fel |
|---|---|---|---|
| [#680](https://github.com/Carneteg/Project-Zeus/pull/680) | `8eb5b070052c264852a8691c51503931515ed352` | 4/4 gröna | publish |
| [#677](https://github.com/Carneteg/Project-Zeus/pull/677) | `eaf71a2519b5fae60df0d09df2200258957beaa9` | 0/4 gröna | inga lästa röda |
| [#676](https://github.com/Carneteg/Project-Zeus/pull/676) | `39f2dcadbbb5c8735760383a5177a6501b7c08c2` | 4/4 gröna | publish |
| [#675](https://github.com/Carneteg/Project-Zeus/pull/675) | `a19975ec421d372783d65212c0edc17ec6fff918` | 4/4 gröna | publish |
| [#673](https://github.com/Carneteg/Project-Zeus/pull/673) | `572427cf87a9bf2fac5fa03212bb1300b1945ec6` | 4/4 gröna | publish |
| [#672](https://github.com/Carneteg/Project-Zeus/pull/672) | `1f3b55eb52cef21bf5ad39fa35c1beec9f93fdbb` | 4/4 gröna | publish |
| [#669](https://github.com/Carneteg/Project-Zeus/pull/669) | `a646102771f288ef2350521c14cf116c10cb264c` | 4/4 gröna | publish |
| [#662](https://github.com/Carneteg/Project-Zeus/pull/662) | `120ce1825d7c58ed23825231271dc3ded2da758f` | 4/4 gröna | inga lästa röda |
| [#660](https://github.com/Carneteg/Project-Zeus/pull/660) | `c2d10b89a4eb3b22f95a13aec473b21f630f35fd` | 4/4 gröna | publish |
| [#651](https://github.com/Carneteg/Project-Zeus/pull/651) | `fabd6d2392eb9dae4fcc75b544140377a8667e5d` | 4/4 gröna | inga lästa röda |
| [#650](https://github.com/Carneteg/Project-Zeus/pull/650) | `989c3ca812654020132c3679517dec46958c4db0` | 4/4 gröna | publish |
| [#649](https://github.com/Carneteg/Project-Zeus/pull/649) | `b79967e945c23e2e4331e33afe00e60b6ad8a39a` | 4/4 gröna | inga lästa röda |
| [#648](https://github.com/Carneteg/Project-Zeus/pull/648) | `0e4af065efeefcc0b4f3a326e77281f7d65db696` | 4/4 gröna | inga lästa röda |
| [#645](https://github.com/Carneteg/Project-Zeus/pull/645) | `0684b03435a8d3b753214d0d1d0f86cd352963c7` | 4/4 gröna | inga lästa röda |
| [#567](https://github.com/Carneteg/Project-Zeus/pull/567) | `802e48cd2bbdf7b479c0f8f21f3070a44d07bf86` | 4/4 gröna | inga lästa röda |
| [#565](https://github.com/Carneteg/Project-Zeus/pull/565) | `c6670532cdf2d29679b50c4a3529a45bca24c681` | 4/4 gröna | inga lästa röda |
| [#562](https://github.com/Carneteg/Project-Zeus/pull/562) | `7a7a9f41e86a58807889ff94a955ca937c570b83` | 4/4 gröna | inga lästa röda |
| [#559](https://github.com/Carneteg/Project-Zeus/pull/559) | `6da821b17da84c638dfb21c2066e0d8d4c039abe` | 0/4 gröna | publish |
| [#558](https://github.com/Carneteg/Project-Zeus/pull/558) | `aee7871286dcaeb4a9cb40911326c888d4fb0f3c` | 0/4 gröna | inga lästa röda |
| [#557](https://github.com/Carneteg/Project-Zeus/pull/557) | `4110f8d3a4e6458536b10eda2268ce8b00b01edc` | 4/4 gröna | inga lästa röda |


20 öppna PR lästa. Fulla checks och commit-statusar finns i intilliggande maskinläsbara inventeringskvitto. Ett rött separat publish-jobb redovisas även när kodjobben är gröna. Listan är en tidsbunden inventering, inte mergegodkännande.

## Samordning och M4

#670 och #143 är gemensam backlogg. Root skriver policyintegration; läsutredaren skriver ingen fil. #676:s C-listeförslag förblir inaktivt och dess aktiva klassning får inte ändras här. #673:s testfixturer och #675:s modellåterhämtning hålls separata. #669 löser säker HTTP-diagnostik även utan obligatorisk AI-granskare och ska därför fortsätta inom befintligt scope. #678 är redan mergad; inga nya aktiveringar eller betalda Kimi-prov görs enbart för ACK. #645:s obligatoriska oberoende granskningsfunktion ska inte aktiveras som generell spärr; dess verkliga säkerhetsfynd består. Paperclip-/repoanalysen i #679/#680 fortsätter separat och påverkas inte av denna inventering.

M1 visar att enbart borttagen ACK-rad i Python inte räcker: DB- och leveransgrindarna kräver egna versionsbundna ersättningsbevis. M3 är inte komplett förrän dessa kedjor är testade; ingen policytext friskförklarar drift.

## Uppföljning efter säkerhetsfortsättning275/276

Läsning av aktuell producentkod bekräftar att253:s separata kvittoregistrerings-API ännu saknar faktisk Python-/workflowproducent i repot. Det är ett latent API med äldre AI-fält, inte en verifierad aktiv molnpipeline. Funktionen får ingen ny aktivering här.275 erbjuder intern kompatibel verifiering för legacytask-/FK-grindarna.276 tar bort de inventerade rena granskarspärrarna före byggstart; slutlig automatisk plan-/provmatning är fortfarande separat införandearbete. Intern kontroll har dessutom tätat den äldre kvittovägens möjlighet att dölja ett motsägande aktuellt CI-/fynd-/kvalitetsresultat. Historiska rapporttabeller ovan är fortsatt tidsbundna ögonblicksbilder, inga nya mergegodkännanden.
