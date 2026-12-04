# Produktförslag: huvudagent, underagenter och Tobias

Ägarbeslut 2026-12-02, [#1284](https://github.com/Carneteg/Project-Zeus/issues/1284). Den detaljerade införandespecifikationen och acceptansfallen finns i ärendet.

## Regel

För nya produkter och större produktförändringar tar en skrivskyddad underagent fram ett avgränsat förslag. Huvudagenten granskar det mot ägarens instruktion, befintlig kod, faktisk kapacitet och mandat. Tobias beslutar om den samlade leveransen före bygge. Godkännande baseras på belägg, aldrig på att viss tid har gått.

Ett giltigt tidigare ja återanvänds. Tekniska rättningar inom godkänd omfattning kräver inget nytt projekt-ja. Materiellt ändrat mål, omfattning, budget eller annan ägarreserverad fråga följer ordinarie beslutsväg. Vattenprovets godkända arbete återöppnas inte.

| Roll | Vem avropar och när? | Modell |
|---|---|---|
| Huvudagent | Ordinarie projektledare aktiveras av behörig order. Äger sammanvägning, delegation och återupptagning. | Växeln väljer en behörig modell för klass/arbetsyta. Önskad kandidat för kvalificerad sammanvägning: gpt-6.1-sol; måste först verifieras för den klassen. |
| Förslagsunderagent | Huvudagenten avropar när produktförslag saknas. Läsning, förslag, risk, kostnad och produktprov. | Billigast verifierade tillräckliga modell i skriva. gpt-6-luna är observerad i vattenexpertens återrapportering 2/12, ingen permanent prioritering. |
| Kritikerunderagent | Huvudagenten avropar separat instans vid motsägande belägg, stor ändring eller väsentlig säkerhets-/kostnadsrisk. | Behörig granskningsmodell; gpt-6.1-sol har godkänt klassprov i granska från 29/11. Befintlig leverantörsregel för kodgranskning gäller. |
| Huvudagent som byggare | Efter giltigt ja, registrerad budget/mandat och godkänd byggplan. Ensam produktkodskrivare i reserverad leverans. | Verkligt tillgänglig och behörig modell i koda-liten/koda-stor. Kan skilja sig från förslagsmodellen. |
| Produktprov | Efter bygge/publicering på rätt version. | Vanliga tester och faktisk produktobservation är beviset. AI-omdöme ersätter dem inte. |

Underagenten rapporterar till huvudagenten och avropar inte nya huvudagenter. Den får inte skriva produktkod, ändra mandat eller godkänna sig själv. Projekt kan ha oberoende huvudagenter.

## Modellkvitto och korta svar

Modellnamnen ovan är daterade observationer eller Codex genomförandeförslag, inte hårdkodade modellval eller aktiverade anropsvägar. Anropsväg, klass, rättighet, aktuellt pris och reservation ska vara verifierade. Granskarprovet ensamt ger inte planeringsmandat. Behöriga modeller från övriga leverantörer får väljas enligt samma kontroller.

Före avrop syns roll, vald provider och exakt model-ID, projekt/order, krav- och källversion, huvud-/underagent-ID, tillåtna verktyg, svarstak, kostnadsreservation, stoppvillkor och mottagare. Efteråt sparas faktiskt körd modell, reservbyte med orsak, utfall och verklig eller uttryckligen okänd kostnad. Föreslagen, vald och faktiskt körd modell hålls isär.

Varje underagents huvudrapport är högst 180 ord: rekommendation, konkreta belägg, viktigaste risk och nästa steg. Fördjupning länkas separat. Befintliga strängare token-/kostnadstak gäller. Ingen blind rundgång; omtag kräver ändrad strategi och befintliga försöksgränser.

Tobias får ett samlat kort med vad/varför, avgränsning, kostnad, viktigaste risk och klart-när. Samma godkännande efterfrågas inte igen.

## Införandestatus

Styrinstruktion för arbetande parter; dokumentmerge bevisar inte automatisk delegation i Zeus runtime. #1284 äger kartläggning och minsta runtimeändring via befintlig projektledare, roll-logg och ägarbeslut. Ingen parallell kö.

Codex äger specifikation/integration, Claude tillämplig DB/drift enligt aktuell bemanning. ChatGPT är strategisk dialog. Klientnamn är inte modell-ID:n. Granskning, pengar, mandat, säkerhet och drift följer befintliga kontroller.

Före runtimeinförande prövas verkligt modellkvitto, nekad underagentskrivning/mandatändring/egen godkännanderätt, ingen tidsstyrd acceptans, återbrukat giltigt ja, teknisk återhämtning utan nytt projekt-ja, rätt affärsfråga vid materiell ändring, projektisolering och versionsbundet produktprov.
