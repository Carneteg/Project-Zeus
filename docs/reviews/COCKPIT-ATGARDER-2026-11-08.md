# Befintlig Cockpit: åtgärder och väntan

Direkt ägaruppdrag 8 november, veckopunkt 5, #670. Byggare: Codex.
PR #674 är staplad på #665; dess basrättning och befintliga funktioner bevaras.
Gemini måste granska exakt sluthead. Detta dokument är inget slut-ACK.

## Beteende

| Grupp | Villkor | Åtgärd |
|---|---|---|
| Behöver min åtgärd nu | Färska källor, fyra obligatoriska gröna CI-jobb, faktisk Gemini-review av samma head utan höga/kritiska fynd, färdigt förslag och en avstämd fråga eller ett giltigt tidigare ja | Beslutskön, eller GitHub för den manuella skyddade mergen |
| Väntar på Zeus eller extern part | Granskning, rättning, CI, basgren, köavstämning eller resultatverifiering återstår | Ansvarig och nästa steg; ingen Ja-knapp |
| Kommande beslut | Underlaget är ofärdigt, oläsbart, inaktuellt eller saknar verifierad koppling till beslutet | Zeus säkerställer underlaget |

Varje kort visar ansvarig, blockerare, konsekvens, nästa steg och bevis.
Väntande kort är hopfällbara. Befintliga projektknappar, karta och arbetsrörelse finns kvar.
Läsfel, timeout och för stora urval blir okänt, aldrig noll. En ny head är ett nytt granskningsunderlag.

## Källor och avstämning

Synken läser GitHub med befintlig läsbehörighet. `scripts/merge_vakt.py` äger fortfarande C-listan.
PR-text kan inte göra CI eller granskning godkänd. Granskarens bot-ID, review-commit och fynd prövas.
Head läses igen efter evidensinsamlingen. Endast de fyra obligatoriska kontrollerna räknas som deras CI-kvitto.

272 återanvänder `zeus_arende` med klass info: dessa poster startar inte utredningsmodeller.
En smal service_role-RPC synkar bara denna producents infoärenden och osvarade frågor om manuell skyddad merge.
Den generella interna ärendefunktionen öppnas inte, och webbläsaren får ingen rapport-/skrivrätt.
Läsning använder tabellens befintliga ägar-RLS och den uttryckliga klientkontraktslistan.

Avstämningen låses per PR. Ett saknat köärende skapas först med färdigt underlag.
Befintliga svar skrivs inte om. Ett giltigt ja måste vara besvarat och bundet till samma PR/head.
Ett annat tidigare beslut blir Zeus avstämningsarbete, inte en ny dubblettfråga.
Den nya frågan har typ ovrigt: ett ja beställer aldrig automatmerge eller produktionsmigration.
Skyddad merge utför Tobias i GitHub. Nekat svar på samma head frågas inte igen.

En merge är inte ett resultatkvitto. Endast faktisk merge-commit med gröna obligatoriska CI-kontroller
får markera denna mergeuppgift löst. Drift och projektleverans ingår uttryckligen inte i det kvittot.
Inga budgetar, nycklar, verkliga försöksräknare eller befintliga RLS-policyer ändras.

## Verifiering och återstående grindar

- Skrivskyddad GitHub-kontroll av #666/head `215eb562ca3ddbffa43958d49ebe09fa4ba9637f`:
  `ci=gron`, `granskning=saknas`, `redo=false`, `kallor_ok=true`.
- 18 befintliga synkprov och 17 nya Python-prov, inklusive klientens gränsfall, passerar lokalt.
- 33 v3-klientprogram och build --check har körts lokalt; slutversionens CI är det bindande kvittot.
- SQL-självtestet prövar granskning, saknad fråga, idempotens, giltigt ja, ändrad head, läsfel och verifierat utfall med rollback.
- CI:s browserprov prövar dessutom den verkliga komponenten vid 1280 och 390 px. Lokalt saknades Chromium;
  nedladdningen gav en tom ZIP och räknas inte som godkänt browserprov.
- Faktisk Gemini-dygnskvotvarning finns i #674/6725294673. Ingen granskning av sluthead eller egen ACK påstås.

Inget är driftsatt. Ordning: #665, synkning mot main, grön CI och Gemini på exakt sluthead,
ägarmerge samt Supabase-gren → rollback-torrkörning → zeus-drift-godkand med faktiskt ja i DRIFT_JA.json.
Mellan kodmerge och godkänd installation av 272 fortsätter den befintliga arbetssynken.
Endast exakt HTTP404/PGRST202 för den nya RPC:n behandlas som ännu ej installerad;
nya PR-åtgärder hålls då tillbaka och underlaget visas som saknat. Andra DB-fel förblir fel.
Efter godkänd installation använder nästa ordinarie synk samma väg utan ny flagga eller behörighetsändring.
Återställning: revert av denna PR och avstängd publicering före eventuell rollback av 272.
Historiska ärenden och svar raderas inte. Inga direkta betalda modellprov har körts; chatt-/CI-kostnad är okänd.

Qodo6725417721: det höga fyndet om äldre mergerader har reproducerats rött och rättats grönt.
Nullable head accepteras bara för historiska mergerader; åtgärder kräver fortfarande exakt matchande head.
Även tre Medium är rättade: terminala frågor rapporteras som Zeus-avstämning, mergerader utan resultatbevis
blir väntande, och en sentinelrad skiljer exakt500 från ett faktiskt större urval.19 klientgränsfall passerar.

Qodos senare driftsättningsfynd hanteras med det testade HTTP404/PGRST202-vänteläget ovan.
Browser-CI visade även att en oförändrad avstämning inte får tvinga om kartan: en sparad signatur
för själva åtgärdsbilden behåller den befintliga arbets- och terminalsignalen mellan läsningarna.


## Avgränsat driftbeslut8nov

Tobias: ”skippa gemini och pusha till drift idag då det är kvotstopp uppenbarlien, gäller även 665 när det ärklart”. Gemini-väntan för just #674/#665 är undantagen; tidigare beskrivningar av det återstående hindret är daterade före detta beslut. Inget eget oberoende ACK ges. Exakt slutversion ska ha fyra gröna obligatoriska CI-kontroller; Qodos faktiska omgranskning redovisas separat. Andra PR:ers granskningsgrindar förblir oförändrade.

Ditt ja registreras för272 i DRIFT_JA.json med ordagrant citat/källa. Det skapar inga påhittade ägarsvar i databasen. Supabase-gren, rollback-prov, ordinarie zeus-drift-godkand och faktisk återläsning gäller fortfarande. #665:s rättning behålls: verifierade celler försvinner inte vid metadatafel, men identitet och budget blir okända. Ingen nyckel eller policy ändras av undantaget. Ingen drift är verifierad av denna text.


Undantaget verkställs som en uttryckligen ägarbeställd, manuell GitHub-merge av Codex utanför Cockpits automatiska rapportväg. Det är ingen permanent tillåtelselista i koden: före dessa externa merger kan synken fortfarande visa saknad Gemini-review, medan PR:ernas egna statusblock anger CI/leverans. För övriga PR:er krävs fortsatt faktisk review. Efter verifierad merge gäller mergeresultatet, inte ett påhittat gransknings-ACK.

Qodos versionsfynd:272:s godkännande innehåller nu sql_sha256=d41f34da025253c0b92e53bd626a672478276c830b3ac38cc4515342e5c90727. Preflight och körstegets förnyade listläsning nekar en annan SQL-text. Endast godkännanden som uttryckligen innehåller digest får den extra bindningen; äldre beslut får oförändrat beteende. Prov verifierar godkänd text, ändrad text, ogiltig digest och äldre format. Inget självtest raderas.


Stegvis leverans: UI-koden kan publiceras före272 utan installationspåstående. Befintligt arbetsläges uttryckliga granskningsväntan, exempelvis #666, bevaras som väntan även när rapportunderlaget ännu saknas. Texten ger aldrig en åtgärdsknapp, ett ja, en godkänd review eller ett löst resultat. Efter272 ger nästa ordinarie synk fullt versionsbundet underlag. Ett nytt klientprov täcker denna ordning och förbjuder att PR-text gör ett kort svarbart.
