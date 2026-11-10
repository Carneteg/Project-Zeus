# M3 — Övriga sex repositories

Datum: 2026-11-09. Ansvarig sammanställare: Codex (OpenAI). Status: sex avgränsade källanalyser sparade och exakt fjärråterlästa före denna syntes. Ingen upstreamkod har körts eller importerats. Upstreamdrift och analyskostnad i SEK är Ej verifierat.

## Resultat per repo

| Repo | Låst commit | Nivå nu | Behov, skillnad och rekommendation |
|---|---|---|---|
|obra/superpowers|22f0b463e7a5e579904dd6211a520321035526f7|Studera|M1.2: skillkvalitet och korrekt återupptagen delrapport. Läs beteendeprov/handling-reports; tillför ingen egen orkestrering. Lokal gitignorerad progressmapp är inte permanent lagring.|
|stablyai/orca|c897ae4649b717221fff0785fa9041bb29d84e33|Studera|M1.1: tappat kvitto, samtidiga avslut och ingen blind omkörning. Lästa testmönster är relevanta; SQLite-/daemon-/worktreeplattform skulle dubblera Zeus.|
|langchain-ai/langgraph|e5e37b5d70dbfd93c7006bd90a658c6179a95946|Studera|M1.1/M1.2: beständig delresultatidentitet och deterministisk replay. Två tidigare registervalda filer är byteidentiska; inget nytt värde antas från commitbytet. Paketimport vore BK-C.|
|public-apis/public-apis|88706670ac0ffaad7bf3c6307747e2515f638bed|Studera/upptäckt|Öppet #86 ger behov av källor för lokala poddar. Faktisk katalog finns nu, så gamla arkivets frånvaro får inte återanvändas som nutida avslag. Inget enskilt API är valt eller villkors-/kostnadsverifierat.|
|langgenius/dify|c4da2670c0139a6603e29b261349dd3bdf24e2e9|Studera; kodstopp|M1.4: rätt beslutsyta, paus och synligt svar efter resume. Modifierad Apache med extra villkor faller utanför tillåtelselistan; inga Dify-filer eller paket tas in.|
|n8n-io/n8n|fd1a479662c7fc2db8ca9d614a70a60df472210d|Studera; kodstopp|M1.1/#86: felklassad återstart och RSS-intag. Sustainable Use/fair-code stoppar kopiering/ramverk enligt ägarens regel; ytterligare Bull/Redis/state behövs inte bevisligen.|

## Beständiga delrapporter

- [M3-A: Superpowers/Orca](M3_A_SUPERPOWERS_ORCA.md), ansvarig m1_skills: README, licenser, relevanta program-/testfiler, paket, releases och felrapporter. Sparad commit b9f83962e7a612a5fcaeda0a3fcfcc7f2d9384a0.
- [M3-B: LangGraph/Dify](M3_B_LANGGRAPH_DIFY.md), ansvarig m1_governance: tidigare registerdelta och versionsbundna kod-/licensreferenser. Sparad commit 7c343f8c39966bf733552f8a843949ba22dcd981.
- [M3-C: Public APIs/n8n](M3_C_APIS_N8N.md), ansvarig m1_cockpit: katalogdelta, konkreta #86-kopplingen, licensgrind och återhämtningskod. Sparad commit f732039ad4b1df07e2b88f4a62d8883598a1bd23.

Alla tre har återlästs och jämförts med exakt ursprungligt innehåll. Fulla SHA-256/Git-blobbar finns i READBACK_MANIFEST.json. Dessa läsanalyser är inte oberoende annan-leverantörs slut-ACK.

## Överlapp med Paperclip och Zeus

[M2](M2_PAPERCLIP_ANALYSIS.md) verifierar Paperclips hierarki, checkpointmanifest, kvotobservation, budgetreservationer och projektåtkomst. Samma ansvarsområden återkommer i de andra repositorierna:

| Ansvar | Relevanta jämförelser | Begränsning |
|---|---|---|
|Sparat delresultat/återstart|Zeus checkpoints; Paperclip agent files; LangGraph pending writes; Orca settlement|Välj högst tre studieobjekt per konkret behov. Ingen ny parallell stateauktoritet.|
|Skillkvalitet/proveniens|Zeus tre skilllager; Superpowers beteendeprov; Paperclip snapshots|Testidéer kompletterar befintlig metod. Varken en prompt eller hash bevisar kontinuerligt lärande.|
|Korrekt väntan och beslutsyta|Zeus beslut/272; Dify human input; Paperclip approvals|Zeus mandat, C-lista och exakta-head-grind behålls. Dify-kod är stoppad.|
|Externa integrationer|Public APIs upptäckt; n8n RSS; Zeus befintliga projektadaptrar|Katalog/connector ger inte API-avtal, datarättigheter eller verifierad projektleverans.|
|Projektisolering|Zeus workspace/project/digest; Paperclip company/project; Orca hostlineage|Identiteterna är inte likvärdiga åtkomstgränser; ingen av dem kan antas ersätta Zeus projektskydd.|

## Källstyrka, kostnad och nästa steg

Verifierat: namngivna filer, 40-teckens commits, licenser på samma commit, deklarerade beroenden och förekomst av relevanta testfall. Dokumenterad eller rapporterad funktion: README-/releaseuppgifter och öppna fel; dessa är tydligt märkta i delrapporterna. Ej verifierat: upstreamtestutfall, faktisk drift, full transitiv licens-/sårbarhetsgranskning, produktionskompatibilitet, faktisk tidsvinst och SEK-kostnad.

Faktisk kostnad per del och sammanställning: **Ej verifierat**. Inga nya Zeus-modellanrop eller reservationer har initierats i analyserna. GitHub/ChatGPT/verktyg/CI-kostnader är inte därmed noll. Tidigare 11,6901 kr tillhör Polymorphic och står separat i COST_LEDGER.json.

Nästa tillåtna steg: M4 jämför tre arkitekturscenarier utifrån nu beständiga M1–M3. Inga piloter eller ny funktionalitet startas. Fortsatt granskning och driftreparation följer befintliga arbetsägare; inga tidigare ägarbeslut ändras.
