# Roadmapens läge 2026-11-15

2026-11-15 · Claude Code på Tobias beställning · underlag main `f2774113` (2026-11-15 16:23 CET) och produktionen läst med SELECT samma eftermiddag (Supabase `zxxxmxrhvhxpvgqebqhb`).

Dokumentet är en lägesavstämning av [roadmapen](ROADMAP-FORMAGOR-2026-11-12.md) och [byggplanen](ROADMAP-BYGGPLAN-2026-11-12.md) (#770). Det ändrar inga grindar, roller eller beslut. Det är underordnat `docs/ZEUS-UPPDRAG.md`, `docs/zeus/AUTONOMI.md` och [genomförandeplanen](GENOMFORANDEPLAN-2026-10-26.md). Enligt Tobias beslut 2026-11-12 ska Kommandobryggans roadmap bära läget (paket R0.2). R0.2 är inte byggd, och tills dess står läget här, i #143 och i `docs/zeus/LAGE.md`.

**Evidensord.** Statusorden betyder olika saker. **Byggd** betyder mergad till main. **Verifierad** betyder att ett prov har gått igenom på exakt den version som avses. **Driftsatt** betyder installerad i produktionen med kvitto från `zeus-drift-godkand`. **Såld** betyder att en verklig intäkt är avstämd. Varje påstående är märkt som **observerat** (läst i repot eller produktionen i dag), **härlett** (slutsats av det observerade) eller **okänt**.

## Slutsats

- **Våg 0 är nästan klar.** Fjorton migrationer är driftsatta sedan 12 november, med kvitto: 302–309, 312–314, 318, 269 och 282. Det som återstår är molnet, de gröna nätterna (K8) och Kimis K3-prov.
- **Etapp 0 och 1 har röd evidens** (observerat):
  - nattens självtest har slutat på tidsgränsen fem nätter i rad;
  - molnet är av, och inget uppdrag har skapats sedan 14 november 20:07 CET;
  - det finns ännu inget rollbackbevis för någon kritisk merge.
- **Skalregeln gäller därför.** Inga nya projekt, agenter eller leverantörer startas.
- **Viktigast härnäst** är kedjan som gör 316 användbar och 318 bevisad:
  1. #833: drift för 316 och 317.
  2. #832: 319.
  3. Molnet på.
  4. Bevisproducenten E1→E4.
- **Inget är sålt** (observerat, oförändrat sedan 12 november). Ingen intäkt är verifierad, och ingen produkt är levererad.

## Klart sedan 12 november

Alla rader nedan är byggda och driftsatta. "Driftsatt" bygger på två observationer: raden finns i produktionens `supabase_migrations.schema_migrations`, och det finns ett kvitto på main. Undantaget är 282, se nedan.

| Migration | Innehåll | PR (bygge / drift-ja / kvitto) | Installerad (UTC) | Verifierad i drift |
|---|---|---|---|---|
| 302 | Tabellåsen i självtest 226 väntar högst 3 s | #768 / #769 / #772 | 2026-11-12 18:06 | Efterprov i driftflödet (kvitto). Nattens självtest är rött, se nedan |
| 303 | Leverantörsborttaget, K6 | #745 / #774 / #776 | 2026-11-12 20:12 | Efterprov (kvitto) |
| 304 | Källan för "Pågår nu" (Kommandobryggan E) | #777 / #779 / #780 | 2026-11-13 05:15 | Efterprov (kvitto). Ingen vy läser `zeus_pagar_nu` (observerat i `sites-admin/`) |
| 305 | "Pågår nu" visar senaste lyckade rapport | #781 / #783 / #784 | 2026-11-13 07:01 | Efterprov (kvitto) |
| 269 | Utredning till beslut, omskriven | #786 / #790 / #792 | 2026-11-13 12:48 | Efterprov (kvitto) |
| 282 | Projektimport med isolerad fixtur | #787 / – / **#794 öppen** | 2026-11-13 13:31 | Installerad enligt produktionen. `STATUS.json` på main listar den ändå under `ej_i_drift`, se Avvikelser |
| 306 | Läshinder i underlagskön syns (Mingle) | #791 / #795 / #796 | 2026-11-13 14:12 | Efterprov (kvitto) |
| 309 | Gamla tekniska larm blir inga ägarfrågor | #798 / #800 / #801 | 2026-11-13 16:34 | Efterprov (kvitto) |
| 307 | Återstart lägger tillbaka projektets fas | #802, #804 / #803 / #806 | 2026-11-14 07:25 | Efterprov (kvitto) |
| 308 | Ett läge per projekt ur en källa (Projektresan 1a) | #797 / #807 / #808 | 2026-11-14 09:01 | Efterprov och baslinjen 20/0/160/1 (kvitto) |
| 312 | Pausen låser projektets rad före pausraden | #811 / #812 / #813 | 2026-11-14 13:22 | Efterprov (kvitto) |
| 313 | Projektläget: förplan, urval och vald byggare | #810 / #816 / #819 | 2026-11-14 17:41 | Efterprov (kvitto) |
| 314 | DDL-vakten godtar en drift via `zeus-drift-godkand` | #814, #831 / #823 / #824 | 2026-11-14 21:54 | Efterprov (kvitto). Uppföljningen #831 (DROP-räkningen) är mergad, men den ändrar inte SQL314 |
| 318 | Projektresan del 1: rapporten kan inte dö tyst | #826 / #829 / #830 | 2026-11-15 09:21 (10:21 CET) | **Bara installerad.** Tabellen `zeus_projektanalys_avsnitt` har 0 rader (observerat). Beviset att en analys sparas löpande kräver molnet och workerändringen i 319 |

Följande är byggt utan SQL:

- **Kommandobryggan:**
  - förenklingen efter skisserna (#775);
  - etapp 1b, där Kommandobryggan läser projektens läge (#815);
  - uppföljningarna #821 och #825.
- **Växeln:**
  - kontrollprovets rättningar och klasstaket (#782);
  - en obekräftad modell får arbeta efter de verifierade (#785).
- **Mingle:** commits över 64 KiB (#793).
- **Strukna migrationer:** 131 och 222 är strukna (#805, Tobias: "Stryk båda").
- **Projektresan:** planen är införd (#818, `docs/zeus/PROJEKTRESA.md`, godkänd 2026-11-14).

**Våg 0 i byggplanen, avstämd:**

| Pågick 12 november | Läge 15 november | Evidens |
|---|---|---|
| 302 | Driftsatt | Observerat |
| 303 (#745) | Driftsatt | Observerat |
| Kimi K3 kontrollprov | Okänt | Inget kvitto på main sedan #782 |
| Cockpit B och C (Codex) | Byggd i delar (#775, #815, #821, #825). Okänt om B:s fyra block är kompletta | Härlett |
| Kommandobryggan D och E | E byggd och driftsatt (304, 305). Ingen vy visar `zeus_pagar_nu` | Observerat |
| K8, tre gröna nätter | **Röd.** `zeus-sjalvtester` har gett "statement timeout" varje natt 11–15 november, senast i `zeus_bygg_tokenunderlag` via `zeus_modell_prognos_sek` | Observerat i `cron.job_run_details` |

## Mergat men inte i drift

| Migration | Innehåll | Grind som återstår | Ägare |
|---|---|---|---|
| 316 (#827, `94b9a715`) | Mergevakten godtar ägarens Cockpit-ja, men verkställer bara med giltig kritisk kvalitet (Tobias 2026-11-15: "Följ Codex") | Tre steg: (1) #833 mergas, och det är Tobias klick eftersom `DRIFT_JA.json` är C-listad; (2) `zeus-drift-godkand` med torrkörning, efterprov, hash och advisors; (3) kvitto | Tobias (merge), driftflödet |
| 317 (#828, `f2774113`) | Ägarens beslut fryses när svaret är satt, och statusövergångarna går bara framåt | Samma som för 316. 317 körs efter 316 i nummerordning | Tobias (merge), driftflödet |

Följande är observerat i produktionen i dag: varken 316 eller 317 finns i `schema_migrations`. `STATUS.json` listar båda under `ej_i_drift`, och `DRIFT_JA.json` på main har ännu inte numren 316 och 317.

**Att 316 är driftsatt räcker inte** (härlett). Med 316 i drift kan en kritisk PR verkställas via Cockpit-ja först när `isolerad_provning` och `rollback` kan bli giltiga. Det kräver bevisproducenten (E1–E3, och E4 eller ett beslut). Till dess finns bara Tobias manuella merge för kritiska PR:er. Att den vägen påverkas av 316 är inte provat.

## Öppet och vem som äger det

| PR / spår | Vad | Läge | Ägare | Nästa steg |
|---|---|---|---|---|
| #833 | DRIFT_JA för 316 och 317 | Öppen, head `5f4886ef` | Tobias (merge, C-listad) | Merge, sedan driftflödet |
| #832 (319) | Uppföljning av 318 (Qodos fynd på #826) och delsvaret vid max_tokens | Öppen, head `16e29334`. Tobias merge-ja finns | Claude Code bygger; Tobias klickar | Merge, drift-ja och driftflödet. Qodo Medium om indexnamnet ligger i backloggen |
| #834 (E1) | `scripts/isolerat_prov.py`: isolerat prov och rollbackbevis (PG16 med stubbar) | Öppen, head `f16ef03e`. Byggd på gren, inte granskad | Claude Code bygger, Codex granskar | Granskning på exakt head, grön CI, merge |
| #809 (311, Växeln) | Atomisk betaladapter och bekräftad avräkning | Claudes utlåtande: "godkänn efter rättning" | Codex | Lösa STATUS-konflikten och köra nativeprovet |
| #799 (310) | TEXTLÄGE-omtagningen får en startbegäran eller ett synligt hinder (#725) | Claudes utlåtande: "godkänn efter rättning" | Codex | Lösa STATUS-konflikten och köra nativeprovet |
| Nattfixen (`codex/nightly-isolation-20261115`, `b92369e3`, ingen PR) | Isolerat körförslag för nattkedjan (veckopunkt 4) | Fynden H1, M1 och M2 är öppna | Codex | Rättning, PR och granskning. Det är vägen till K8 |
| #817 (315) | Slutavräkning av GitHub-körningar | Öppen, inte i drift | Codex bygger, Claude granskar | Granskning, merge och drift-ja |
| #794 | Kvitto: 282 i drift | Öppen sedan 13 november | Driftflödet (bot), merge av Tobias eller köägaren | Merge. Det rättar `STATUS.json` |
| #820, #822 | Kimis planer: förmågeluckor och Jevs värdeplan | Öppna, bara dokument | Tobias beslutar | Ta ställning efter våg 1 enligt skalregeln |
| Molnet | `exekverare.molnet = false`. Senast ändrad 2026-11-15 06:38 CET (true→false). Senaste uppdrag skapat 2026-11-14 20:07 CET | Inga uppdrag i dag. 3 897 av 3 898 cron-körningar i dag lyckades; den som föll var nattens självtest | Tobias (K2 i Projektresan) | Slås på när 319 är i drift, så att 318 kan bevisas |

Om molnets paus: den rapporterade tiden 14 november cirka 20:19 CET är inte bekräftad i inställningsloggen. Där är den enda ändringen sedan 12 november bytet till false 15 november kl. 06:38 CET. Att inga uppdrag har kommit sedan 20:07 stämmer med en paus kvällen innan, men vilken mekanism som pausade är okänt.

### Backlogg (ingen ägare satt)

- **Qodo Medium på 316, två fynd:**
  - en väntande fråga kan bära inaktuell text;
  - en granskning med status `okand` skapar en dold fråga.
- **Qodo Medium på 319:** indexnamnet krockar.
- **Kommandobryggan "Pågår nu":** källan `zeus_pagar_nu` är driftsatt (304, 305), men det är inte beslutat vem som visar den. Ingen vy läser den i dag (observerat).

## Nästa etapper i prioritetsordning

| # | Etapp | Varför först | Byggare / beslut | Grind |
|---|---|---|---|---|
| 1 | Driftsätta 316 och 317 (#833) | Beslutet finns redan. Etappen stänger luckan i ägarbesluten (317) och binder Cockpit-ja till kvalitet (316) | Tobias merge, driftflödet | Kvitto med efterprov för båda |
| 2 | 319 (#832) till drift | Merge-ja finns. Utan 319 kan 318 inte bevisas | Claude Code. Tobias för merge och drift-ja | Kvitto |
| 3 | Molnet på och driftbevis för 318 | Projektresan del 1 är bara installerad, inte verifierad | Tobias slår på molnet | Polymorphics nästa analys sparar avsnitt i `zeus_projektanalys_avsnitt` även om modellen dör mitt i. Avsnitten ska kunna läsas med SELECT |
| 4 | Bevisproducenten: E1 (#834) → E2 → E3 → E4 | Utan den kan ingen kritisk PR kvitteras via 316. Det finns 0 rollbackbevis i dag | E1 och E3: Claude Code, med Codex som granskare. E2 (workflow) och E4 (KVALITET.md): Tobias egna PR:er | E1 mergad med negativa prov. E2+E3 mergade. Ett första kvitto `iso-681-v1` på en verklig PR |
| 5 | K8: gröna nätter (nattfixen) | Etapp 0:s grind kräver att baslinjen passerar på exakt commit. Självtestet har varit rött fem nätter | Codex. Claude granskar | Tre gröna nätter med molnet på |
| 6 | 311 (#809) och 310 (#799) rättade och driftsatta | Kostnadsledgern och återhämtningen i etapp 1 | Codex. Claude läser slutversionen | Nativeprov grönt, STATUS-konflikten löst, kvitto |
| 7 | 315 (#817) | Okänd runnerkostnad ska förbli okänd och inte bli noll | Codex | Kvitto |
| 8 | E5 (Supabase-gren) och E6 (DB-bundet register) | Krävs för Supabase-ytor och för härdning | Efter Tobias budgetbeslut | Enligt designförslaget |
| 9 | Våg 1 enligt byggplanen: R0.1, R0.2, R0.3, därefter K4–K10 | Först när 1–5 är gröna | Enligt byggplanen | Byggplanens grindar |

Punkt 1–3 kan gå i följd under samma dag. Punkt 4 och 5 kan gå parallellt, eftersom de rör olika filer och olika byggare. Det ryms inom gränsen på tre öppna PR:er per assistent.

## Ägarbeslut

**Taget i dag:**

- Ett PG16-prov får sätta `isolerad_provning`, utom för Supabase-ytor, där en Supabase-gren krävs. Det är fråga 1 i designförslaget, besvarad som "ja med ytregel". Beslutet är muntligt och ännu inte infört i `docs/zeus/KVALITET.md`. Det hör till E4.
- E1, dynamisk SQL: all dynamisk SQL som inte är en enda literal nekas innan klustret startar, och kvittot bär bara fasta felkoder (Tobias, 15 nov). 314 och 318 får därför sitt rollbackbevis via en Supabase-gren.

**Väntar på Tobias:**

| # | Beslut | Blockerar |
|---|---|---|
| 1 | Inget: #833 mergades 17:17 och 316 är i drift. 317 följer efter kvittot. Merge-ja för #799, #832 och #834 är givet; de väntar på Codex-chattens läsning, eftersom Codex-boten har nått sin gräns | Etapp 1 ovan |
| 2 | Drift-ja för 319 efter merge av #832 | Etapp 2 |
| 3 | Att slå på molnet (`exekverare.molnet`) | Driftbeviset för 318, K7, K8 |
| 4 | E2: workflowet `zeus-isolerat-prov.yml` (`workflow_run`, jobbuppdelningen och `checks: write`) | E3 och första kvittot |
| 5 | Bootstrap för E3: manuell merge med ett 277-ärende, eller en annan väg | E3 |
| 6 | Vad som räknas som bevis för kritisk ändring utan SQL. Förslaget är `false` tills vidare | E4 |
| 7 | Supabase-gren (E5): tak per körning och per månad, ett separat token och rätten att skapa och ta bort grenar | Supabase-ytor, E5 |
| 8 | DB-bundet register (E6) som slutmål, och ordningen mellan 316 och E6 | E6 |
| 9 | Vem som visar `zeus_pagar_nu` i Kommandobryggan | Backloggen |
| 10 | Kimis planer #820 och #822 | Inget i kritisk väg. Skalregeln talar för att vänta |

## Koppling till genomförandeplanen

| Del | Etapp | Grind den flyttar |
|---|---|---|
| 302, 303, 307, 309, 312, 314, 317 | 0 Sanning och frys | "Exact current baseline is known", alltså att ett känt läge är driftsatt via ett flöde med kvitto och att vakterna inte larmar falskt |
| 316 och bevisproducenten E1–E6 | 1 Bevisharness | Att deterministiska kontroller inte kan kringgås, och att kvalitet och återhämtning är mätta (rollback- och isoleringsbevis bundna till head och sha256). Den tjänar också etapp 3: "independent review bound to the exact commit, rollback passes" |
| 311 (#809), 315 (#817) | 1 Bevisharness | Kostnadsledgern för hela försöket. Okänd kostnad förblir okänd |
| 310 (#799), nattfixen och K8 | 1 Bevisharness och 0 | Felinjektion och återhämtning ger ett sammanhängande kvitto. Baslinjen passerar varje natt |
| 304, 305, 308, 313, #815, #821, #825 | 0 och byggplanens R2.3 | En sann statusprojektion: läge per projekt ur en källa och "Pågår nu" ur databasen |
| 269, 306 | 1 och 2 | Hinder blir synliga beslut i stället för tysta loopar (roadmapens hindertrappa) |
| 282 | 2 Säker övertagning | En isolerad fixtur vid projektimport |
| 318, 319 och Projektresan del 2–5 | 2 Säker övertagning, sedan 3 | Att baslinjen för importerade projekt blir komplett och överlever ett modellfel. Del 5 (Mingle E2E) är etapp 3 |
| Molnet på | Byggplanens steg 1 (K7) och etapp 3 | Kedjan går ett dygn utan chattsession |

Etapp 4–6 (betalning, compounding och portfölj) har ingen aktiv del. Det följer skalregeln (härlett).

## Avvikelser att rätta

- **282:s status.** Produktionen har `282_projektimport_isolerad_fixtur` (2026-11-13 13:31 UTC), men `STATUS.json` på main listar 282 under `ej_i_drift`. Kvittot #794 är inte mergat. Merge av #794 rättar det. Den här PR:en ändrar inte `STATUS.json`.
- **Molnets paustid.** Uppgiften "14 november cirka 20:19 CET" kunde inte bekräftas i `zeus_installning_logg`, se Öppet.
- **"Alla 24 pg_cron-jobb gröna".** Det stämmer för 23 jobb. Det 24:e, `zeus-sjalvtester`, föll i natt på tidsgränsen. Alla 24 jobb är aktiva (observerat).

## Okänt

- Om Cockpit B:s fyra block är kompletta.
- Kimi K3-provets utfall.
- Varför molnet stängdes av 06:38 CET i dag, och av vem. Loggen säger bara `aktor = sql`.
- Modellkostnaden för arbetet sedan 12 november. Den är inte avstämd i det här passet och ska inte läsas som noll.
