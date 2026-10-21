# Integrationsordning för öppna molnbygg-PR:er — 2026-10-21

## Källäge

- Bas/main: `502dfbe425195edda14f3b23b263f4a46394dab2`.
- Skrivskyddat jämförda PR:er: #116, #119, #125, #126, #127 och #128.
- Varje head är `ahead` och `behind 0` mot denna main samt har 10/10 slutförda gröna check-runs.
- GitHub visar samtliga som `mergeable_state=clean` **var för sig mot nuvarande main**.
- Ingen SQL, UI, workflow, provisionering, rpc_http, flagga, credential, leverantör eller livepipeline har ändrats eller körts av denna granskning.
- Den separata pågående provisionerings-/tilläggsytan i #129 och dess blockerreview #130 ingår inte och förblir orörda.

## Exakt matris

| PR | Exakt head | Funktionella filer utöver egna nya bevisfiler | Aktuell reviewstatus | Exakt CI | Integrationsroll |
|---|---|---|---|---|---|
| #116 | `0324bed65ae99c93125a4c99b65c98441ffd85de` | ny `cloud/test_pipeline_maintenance.py`; felsökningsskill | Claude godkände de oförändrade funktionella blobbarna på originalhead `d0c37cf`; separat oberoende review av hela nuvarande sync-head utan blockerare | 10/10 success; PR `39476982185`, push `39476973557`, preflight `39476982054` | Mest reviewmogen fristående regression |
| #119 | `b33fb34b5a15d181aecbcff0fc469fb3a20324be` | `cloud/publish_validate.py`, `cloud/test_publish_validate.py` | separat Codex-läsreview finns; ingen faktisk Claude-kvittens på aktuell head | 10/10 success; PR `39441541244`, push `39441526784`, preflight `39441541256` | Publisherns testnamnsparitet |
| #125 | `98110b23b0a614797908ac8f803e0ab6aa790114` | `cloud/preview_http.py`, två nya previewtransporttester | separat Codex-läsreview finns; ingen faktisk Claude-kvittens efter framingkompletteringen | 10/10 success; PR `39502760938`, push `39502753316`, preflight `39502760959` | Global-unicastspärr och fail-closed Content-Length |
| #126 | `2cbf1dcfc4e02f6cd458fd8cf0a4df386afb4466` | inga runtime-/ordinarie testfiler; två diagnos-/reviewfiler | oberoende diagnosreview och 10/10 CI | 10/10 success; PR `39485872519`, push `39485824838`, preflight `39485872527` | Historiskt reproduktionskvitto; runtimefyndet rättas nu av #125 |
| #127 | `ab385b57ec53d54aa174e142e790c96b68f6c2d4` | ny `cloud/test_recovery_process_restart.py` | separat oberoende review finns; ingen faktisk Claude-kvittens på aktuell head | 10/10 success; PR `39494628964`, push `39494615154`, preflight `39494628957` | Processavbrotts-/återstartsregression, syntetisk RPC/HTTP |
| #128 | `bdeebdfaebb51306b38109472a32def64787af45` | `cloud/live_pipeline.py`, `cloud/test_trusted_ports.py`, `cloud/test_vercel_keys.py` | separat Codex-läsreview finns; Claude-kommentaren är bara en begäran | 10/10 success; PR `39510708525`, push `39510684953`, preflight `39510708623` | Dubbel ägar-/beredskapsgrind före credentialtransport |

## Filöverlapp och konfliktgrind

De fem leverans-PR:erna #116, #119, #125, #127 och #128 har inga gemensamma
runtime- eller testfiler. De ändrar däremot alla exakt samma tre filer:

- `docs/LESSONS.md`
- `docs/OVERLAMNING.md`
- `docs/SAMARBETE.md`

Varje diff lägger till text vid samma EOF-hunk från `502dfbe`. Nuvarande
`clean` säger därför bara att respektive gren kan jämföras med dagens main.
Det är inte bevis att grenarna kan staplas utan dokumentkonflikt eller att
nuvarande review/CI gäller efter att en annan PR har mergats.

**Obligatorisk integrationsgrind efter varje merge:**

1. uppdatera nästa gren mot den nya main utan att tappa någon append-only-post,
2. kontrollera ny exakt head, föräldrar samt `ahead/behind`,
3. kör alla obligatoriska kontroller på den nya headen,
4. få en ny oberoende diffreview; Claude lämnar områdeskvitto för ändrad cloudkod,
5. merge först därefter genom Tobias befintliga beslutsväg.

Ingen buntmerge och ingen återanvändning av dagens gröna SHA-kvitton.

## Rekommenderad stegvis kö

| Ordning | PR | Skäl och nästa handling |
|---|---|---|
| 1 | #116 | Enda posten med faktiskt Claude-kvitto för oförändrade funktionella blobbar plus separat current-head-review. Tobias avgör om kombinationen uppfyller reviewregeln; annars begärs Claude-kvitto även på sync-headen. |
| 2 | #128 | Högst säkerhetsprioritet: direkt-CLI måste själv stoppa samtliga tre liveoperationer före credentialporten. Rebase mot main efter steg 1, omprov och aktuell Claude-review. |
| 3 | #125 | Stänger både adresspolicyn och det verifierade falskt positiva framingfallet. Rebase/omprov efter #128 och aktuell Claude-review. |
| 4 | #119 | Åtskild validatorfix. Rebase/omprov mot main som nu innehåller gate och previewtransport; aktuell Claude-review. |
| 5 | #127 | Test-only sist så processåterstartsprovet och hela CI:n körs ovanpå den sammansatta runtimekedjan. Fortsatt uttrycklig begränsning: detta är inte verklig Supabase-/SQL-fencing eller full driftacceptans. |

#126 ska inte användas som en andra runtimeleverans. När #125 har mergats och
dess nya head/CI/review är verifierade kan Tobias stänga #126 som ersatt, med
PR:n kvar som revisionsspår för reproduktionen. Fram till dess förblir #126 ett
öppet diagnoskvitto; den får inte misstolkas som rättad transport.

## Beständig uppgiftskö

| Prio | Ägare | Tillåtna filer | Beroende / acceptans | Status / nästa handling |
|---|---|---|---|---|
| P0 | Tobias merge; Claude cloudreview; Codex integration | Endast en vald PR:s befintliga scope per steg | Ny mainbas, bevarade docs, aktuell SHA-review och full grön CI | Börja med #116 enligt ovan; ingen parallell merge |
| P0 | Codex / Claude | #128:s befintliga tre cloudfiler efter överlämning | Båda grindar före credentials för publish/recover/verify | Rebase först efter föregående merge; inga flaggvärden ändras |
| P1 | Codex / Claude | #125:s befintliga previewscope | Fullständig framing + unicast, positiva kontrollfall bevarade | #126:s tekniska fynd täcks; liveacceptans återstår |
| P1 | Codex / Claude | #119:s befintliga validatorscope | Publisher/worker-paritet, full ny CI | Ingen parallell patch |
| P1 | Codex / Claude | #127:s befintliga nya test/proof | Kör på sammansatt main; behåll syntetisk begränsning | Sist i denna stapel |
| Fryst | Befintlig interaktiv ägare / Claude | #129:s SQL/UI/provisioneringskontrakt; #130 review | Separat överlämning och lösta blockerare | Orört av denna granskning |

## Avgränsning

Detta är en käll-, review- och CI-bunden integrationsplan. Den är inte merge,
driftsättning, molnacceptans, riktig leverans, kostnadsmätning eller bevis om
kontinuerlig drift. Migrationsfiler 136–138 körs inte igen. Ingen gammal
workflow-run har återstartats och ingen aktiveringsflagga har lyfts.
