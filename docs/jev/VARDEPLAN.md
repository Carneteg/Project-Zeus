# Jev (TypeSafe) — roll och värdeplan

**Godkänd av Tobias 2026-11-14** (Kimi-sessionen, planläge). Plan, inte pågående uppdrag. Bygger på
247 och MODELLROLLER.md avsnitt 4c — profilens ALDRIG-regler ändras inte. Codex eller Claude bygger,
den andre granskar; Kimi koordinerar. Drift per migration efter Tobias DRIFT_JA.

# Plan: Jev (TypeSafe) — roll i Zeus och maximerat värde

## Vad Jev är (verifierat externt och i repot)

TypeSafes **System One**-modell: typade beslut, inte text. `POST https://api.typesafe.ai/v1/systemone` med `{model, state, questions}` ger strukturerade svar med **kalibrerad sannolikhet och konfidens** per fråga. Tre frågetyper: **Choice** (välj ur lista), **Score** (poäng mot en rubrik), **Noul** (sannolikhet att ett påstående stämmer). 40–200× snabbare och 40–400× billigare än frontier-modeller ([DataCamp](https://www.datacamp.com/blog/system-one-models-jev), [TypeSafe via Vercel AI Gateway](https://vercel.com/docs/ai-gateway/sdks-and-apis/typesafe)). Jev 1.14 (okt 2026) har vision och 256K kontext i opt-in "danger zone" — inte produktionsmoget.

## Zeus i dag (247, MODELLROLLER.md 4c)

- Bara klassen `typat_beslut`, bara frågetypen `choice`, en enda routningsrad (`jev/jev-1.13.0`), ett försök utan reserv.
- Stenhårda spärrar: aldrig validering av uppdrag, aldrig granskning av andras utdata, aldrig kod; `zeus_jev_typat_beslut_guard` låser den ur alla andra klasser; högst 200 anrop/dygn/arbetsyta; ≤40 000 byte indata; styrkontraktet skickas aldrig.
- Pris: 0,47 kr/Mtok in, utdata gratis. Nyckeln fungerar (verifierad i drift).

**Slutsats: Zeus har byggt en noggrann, dyrbar grind runt Jev — men använder den knappt.** `typat_beslut` matas inte av något verkligt flöde.

## Var värdet sitter: Jev som Zeus billiga, kalibrerade beslutslager

Jevs unika styrka är inte att den är billig — det är att svaret bär **kalibrerad konfidens**. Det låter Zeus agera automatiskt (BK-A) när konfidensen är hög och fråga ägaren när den är låg — i stället för dagens antingen-eller: dyr chattmodell eller spröd regex.

Kandidater i befintliga flöden (alla är klassning/triage, aldrig skapande):
- **Felkön**: `zeus_sjalv_fel` klassar "tillfälligt eller inte" med regex i dag → Jev choice + konfidens (färre onödiga ägarfrågor).
- **Idétriage** före Rådet: choice (relevant/nej) + score (potential) — Rådets dyra debatt sparas för det som passerar.
- **Svarshantering** (Instantly-svar): klassning köpsignal/fråga/oj — styr om människa ska kopplas in.
- **Uppdragsklassning**: text → rätt klass (klassa/skriva/koda-liten/koda-stor) före växelns val.
- **Byggkvalitet**: score mot delens klart-kriterier (aldrig pass/fail-grind — det är CI:s jobb; Jev ger en signal, inte ett godkännande).

## Plan — fyra delar

### Del 1 — Score och Noul i växelns adapter
`jev.ts` stöder bara `choice`. Lägg till `score` och `noul` med samma spärrar (samma klass, samma guard, samma dygnstak och bytegräns). Rengöring: svarsschemat utökas, ogiltiga svar nekas som i dag.

### Del 2 — Första verkliga flödet: felkö-klassning med konfidens
`zeus_sjalv_fel` får en Jev-väg: klassa felet (choice) med konfidens. Hög konfidens → som i dag (kör igen / fråga). Låg → ägaren får frågan direkt. Mäter: antal ägarfrågor från felkön före/efter.

### Del 3 — Konfidensgrinden som mönster
En delad regel: Jev-beslut över tröskeln X verkställs inom BK-A, under X blir de en ägarfråga. Tröskeln är en inställning (`jev.konfidens_min`), aldrig hårdkodad. Dokumenterat i MODELLROLLER.md 4c som tillägg — profilens ALDRIG-regler rörs inte.

### Del 4 — Mät värdet
Loggen räknar redan kostnad per anrop. Lägg till: beslut per dag, konfidensfördelning, träffsäkerhet mot utfall (där det går att mäta, t.ex. felkö: rättade klassningen verkligheten?). Rapporten syns i Växeln-vyn.

## Grindar (oförändrade, Tobias profil 2026-11-06)

- Jev validerar aldrig uppdrag, granskar aldrig andras utdata, skriver aldrig kod. Del 1–4 håller sig inom det.
- Ingen ny klass; allt är `typat_beslut` med samma guard, dygnstak och bytegräns.
- Jev 1.14:s danger zone (vision/256K) rörs inte.
- Codex eller Claude bygger, den andre granskar; migration + självtest + rollback; drift först efter Tobias DRIFT_JA.

## Verifiering

- Del 1: jev_test.ts täcker score/noul-svar, ogiltiga svar och spärrarna (ogiltigt_anrop före reservation).
- Del 2: i drift räknas felkö-klassningens konfidens, och antalet ägarfrågor från felkön jämförs före/efter.
- Del 4: Växeln-vyn visar beslut/dag, konfidens och kostnad.

## Antaganden

- Score/Noul i samma klass och under samma tak är inom Tobias 247-profil (det är samma förmåga, fler frågetyper) — men DRIFT_JA beslutas per migration som vanligt.
- Värdemätningen (del 4) kräver att del 2 körts tillräckligt länge för att ha data; den landar sist.
