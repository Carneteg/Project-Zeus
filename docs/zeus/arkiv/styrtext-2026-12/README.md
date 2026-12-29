# Arkiv: styrtexterna före 29 december 2026

De här kopiorna är ordagranna och gäller inte. ROLLER är kopierad från #1856, som stängdes utan merge och hade ett nytt avsnitt om Dot. Tobias beslutade 2026-12-29 att korta instruktionerna ([Zeus-private #46](https://github.com/Carneteg/Zeus-private/pull/46)). Tabellerna visar vart varje regel tog vägen.

**Behållen** betyder samma innebörd med kortare text. **Flyttad** betyder att regeln står i en annan fil. **Struken** betyder att den var ersatt av ett senare beslut eller saknade föremål. **Ändrad** betyder nytt innehåll genom beslutet 2026-12-29.

## AGENTS.md

| Gammal regel | Utfall | Ny plats |
|---|---|---|
| Operativt ansvar 2026-12-04: Zeus och projekt-vd äger tekniska hinder i projekten | Behållen | ROLLER, "Vem gör vad"; UPPDRAG avsnitt 10 |
| Kanon 2026-12-16 p.1: den som granskat mergar, ingen egen PR utom Claude (2026-12-24) | Ändrad: Claude mergar även Codex och Dots tekniska ändringar. Codex och Kodgranskaren mergar som förut det de granskat åt andra | AGENTS, "Granskning, merge och drift" |
| Kanon 2026-12-16 p.2: fyra villkor för merge | Behållen | AGENTS, samma avsnitt |
| Kanon 2026-12-16 p.3–4: merge är inte drift, kvar hos Tobias | Behållen | AGENTS, samma avsnitt och "Alltid Tobias" |
| Kanon 2026-12-16 p.5–6: efterkontroll av OM, krav sänks aldrig | Behållen | AGENTS, "Granskning, merge och drift" |
| Kanon 2026-12-01: bemanning och 60/40 | Behållen, utom att ChatGPT:s roll stryks | ROLLER |
| Direkt produktarbete av Claude och Codex redovisas för sig | Behållen | ROLLER |
| Företräde för leveransprovet 11 december | Struken, provet är klart | – |
| Produktförslag från 2026-12-02 | Behållen | AGENTS, "Slå upp vid behov" |
| Kanon 2026-12-01 p.1–3: tekniska hinder hos Zeus, affärsbeslut hos Tobias, blandade fall | Behållen | AGENTS, "Alltid Tobias" |
| Kanon 2026-12-01 p.4: Claude mergar och driftsätter tekniska rättningar på C-listan efter GODKÄNN, CI och G0-simulering | Behållen för merge. "Rättningar" heter nu "ändringar", enligt besluten 2026-12-16 och 2026-12-24. Drift av en C-listad migration kräver Tobias ja sedan 2026-12-07 och 2026-12-16 | AGENTS; AUTONOMI, "Undantag för C-listan" |
| Kanon 2026-12-01 p.5: styrfiler och grindfiler | Behållen | AGENTS, "Alltid Tobias"; SAMARBETE, "Workflows och grindar" |
| Kanon 2026-12-01 p.7: mått | Flyttad | UPPDRAG avsnitt 11, "Mått" |
| Kanon 2026-11-25: andras PR:er och grenar, massåtgärder | Behållen | AGENTS, "Andras arbete" |
| Kanon 2026-11-23 p.1: bemanning med Cursor | Struken, ersatt 2026-12-01 | – |
| Kanon 2026-11-23 p.2–5: kö, reserv efter 4 timmar, överlämningsfil, små uppdrag | Behållen | ROLLER; AGENTS, "Arbetsgång" |
| Kanon 2026-11-23 p.6–7: granskning, merge, drift | Behållen | AGENTS, "Granskning, merge och drift" |
| Läsordning 0–7 | Ändrad: fem texter, resten uppslag | AGENTS, "Läs före varje uppdrag" |
| R1 kedjesteg i PR, R3 delvis godkänt sparas, R4 frågor, R5 effekt i databasen | R1, R4 och R5 behållna. R3 gäller hur grindar byggs och står i planen | AGENTS, "Arbetsgång" och "Alltid Tobias" |
| R2 framsteg i kedjan, R6 ja-pass en gång i veckan | R2 står i planen. R6 behållen | AGENTS, "Alltid Tobias" |
| Zeus egen verkställare `auto_merge.py` | Behållen | ROLLER |
| Arbetsgång 1–5 | Behållen | AGENTS, "Arbetsgång" |
| Arbetsgång 6: undantag på C-listan | Ändrad: AUTONOMI.md är tillagd som källa, eftersom undantagen står där. Båda villkoren är kvar | AGENTS, "Undantag från C-listan" |
| Arbetsgång 7: ja från chatten förs in i AGARBESLUT först | Behållen | AGENTS, "Alltid Tobias" |
| Kräver alltid Tobias | Behållen | AGENTS och AUTONOMI, BK-B och BK-C |
| Väntan, inget PR-tak | Behållen | AGENTS, "Arbetsgång"; ROLLER, "Öppna PR:er" |
| Slut på varje svar | Behållen | AGENTS |
| Instruktioner för Cursor Cloud | Struken, historik sedan 2026-12-01 | – |
| Slutför uppdraget först, idékö | Behållen | AGENTS, "Arbetsgång" |
| LAGE.md, Codex samordnar 2026-11-07, #681 som frivillig granskning | Struken, redan ersatt | – |
| Samordningsloop, modellregler, blind omkörning | Behållen | AGENTS, "Samarbete"; SAMARBETE |
| Vakten får merga (VAKT) | Behållen | SAMARBETE, "Zeus-vakten" |
| Commit-identitet i Vercel-teamet | Behållen | AGENTS, "Säkerhet"; SAMARBETE, regel 7 |
| Kommunikation mellan Claude och Codex, 3 rundor, mall | Behållen, gäller även Dot | AGENTS, "Samarbete"; SAMARBETE, "Överlämning" |

## ROLLER.md

| Gammal regel | Utfall | Ny plats |
|---|---|---|
| Dot samordnar (2026-12-27) | Ändrad: ensam samordnare | ROLLER, "Vem gör vad" |
| Dot startar utan klartecken och lägger rad (2026-12-29) | Ny, från #1856 | ROLLER, "Dot startar beställda uppgifter" |
| Idékön till Codex och Dot (2026-12-12) | Behållen i kort form. De första raderna (46, 47) och listan över Claudes dåvarande uppdrag är struken | ROLLER, "Idékön" |
| Dot bygger på `codex/`-gren med Codex regler | Behållen | ROLLER |
| Rollkarta, projekt-vd | Behållen | ROLLKARTA.md |
| Områdestabell med reserv | Behållen: Claude och Codex är varandras reserv | ROLLER |
| Avsnitten 2026-11-10 till 2026-11-23 om Kimi, Cursor, Gemini och motpartsgranskning | Struken, ersatta senast 2026-12-01 | – |
| Ingen väntar (2026-11-21) | Behållen | AGENTS, "Arbetsgång" |
| Lågrisk avgörs utan ägarens ja, stående kostnadsja 50 kr | Behållen | ROLLER, "Stående ja från Tobias" |
| Ett uppdrag, en ägare | Behållen | ROLLER, "Reserv och överlämning" |
| Öppna PR:er: inget tak, 2 dygn, parkering i idékön | Behållen | ROLLER |
| Zeus fördelar och följer upp dygnet runt, en stoppad del stoppar aldrig ett projekt tyst | Behållen | ROLLER, "Vem gör vad"; UPPDRAG |
| Definition av klart 1–5, kontrollera i början | Behållen | ROLLER |

## AUTONOMI.md

| Gammal regel | Utfall | Ny plats |
|---|---|---|
| Ändring 2026-12-07, stående drift-ja | Behållen | Samma rubrik |
| Ändring 2026-11-25, det som går att ångra, radering, mekanismerna | Behållen | Samma rubriker |
| BK-A, BK-B, BK-C | Behållen | Samma rubriker |
| C-listan | Behållen ordagrant | Samma avsnitt |
| Bygg framåt, regel 1–7 | Behållen, principerna och lägestabellen kortade | Samma rubrik |
| Inget penningtak utom totaltaket | Behållen, liksom raden om pilotgränsen. Historiken om 235, 252 och 255 struken | "Pengar" |
| Ramen på 2 500 kr för #603 och #610, och högst cirka 300 kr för första piloten i Polymorphic | Struken: ordrarna är stängda och projektet pausat. Startar piloten igen krävs ett nytt ja till kostnad | – |
| Beslutskön, säkerhetsräcken | Behållen | Samma rubriker |
| Dagens grindar och vart de går, Övergången | Struken: plan från november för 229–235 | – |

## CLAUDE.md

| Gammal regel | Utfall | Ny plats |
|---|---|---|
| Granskning, roller, slutför först, slutrad | Struken som dubblett. "Har du ingen roll: bygg, granska eller merga inget" är behållen | AGENTS; ROLLER |
| Publikt repo, inga affärsuppgifter | Behållen | AGENTS, "Säkerhet"; CLAUDE, "Fakta" |
| The board är inte Board OS | Behållen | CLAUDE |
| Kommandobryggan, admin, en exekverare, ingen service_role | Behållen | CLAUDE, "Fakta"; SAMARBETE, "Regler" |
| README uppdateras i samma PR | Behållen | AGENTS, "Arbetsgång" |
| Fem regler för överlämning | Behållen, `strict=false` rättat till att grenen måste vara i fas | SAMARBETE; ROLLER |
| `requirements-cloud.txt` med hash | Behållen | CLAUDE |
| Förbättringsloop och lärdomar vid läsgranskning | Behållen | CLAUDE; skillen improvement-loop |
| api-katalog | Behållen | CLAUDE |
| SQL-villkoret och driftsättning av icke-destruktiv migration | Behållen | AUTONOMI, BK-C; SAMARBETE, "Drift av migrationer"; ZEUS-UPPDRAG |
| Nyckelfakta | Behållen | CLAUDE, "Fakta" |

## SAMARBETE.md

| Gammal regel | Utfall | Ny plats |
|---|---|---|
| SAMORDNING-1–8 och MODELLRUTT-1–7 | Behållen ordagrant | Samma tabeller |
| ORDER-1–7 | Behållen, ORDER-7 ändrad: Dot samordnar | Samma tabell |
| VAKT-1–6 | Behållen ordagrant, utom att OVERLAMNING.md i VAKT-3 är ersatt med `docs/zeus/overlamning/` | Samma rubrik |
| Qodo är borttaget (2026-11-25) | Struken som upplysning. Qodo har ingen roll i ROLLER | – |
| Drift av migrationer, markören | Behållen | Samma rubrik |
| Workflows och undantagna grindar (2026-11-16) | Behållen, med förtydligandet att Claude bygger och granskar och Tobias mergar | "Workflows och grindar" |
| Regler 1–7 | Behållen. Regel 2 (passlogg), 3 (PC-workern) och 4 (var service_role finns) uppdaterade | "Regler" |
| Rollavsnitt från 2026-10-11 till 2026-11-17, uppgiftsundantag 212, research, spec v4 | Struken, historik | – |
| Passloggen | Arkiverad, avslutad sedan november | – |

## Övriga filer

| Fil | Utfall |
|---|---|
| OPERATIVT-MANDAT.md, MALBILD.md | Flyttade till UPPDRAG.md, avsnitt 10 och 11. Avsnitt 1–9 är oförändrade, ingressen är kortad med evidensgrindarna kvar |
| OVERLAMNING.md, TODO.md | Arkiverade |
| `docs/cloud/KONTEXT.md` | Oförändrad. Meningen "Inget publiceras utan Tobias beslut" är äldre än beslutet 2026-11-25, men ändras bara som en egen fråga |
| Skillen agent-samordning | "AI review is optional" borttaget, stred mot AGENTS |
| Skillen improvement-loop | Läser korta LESSONS.md och söker i LESSONS-LOGG.md |

## LESSONS.md

Delad i #1862. Avsnitten märkta "binding" är sammanfattade i den korta filen. Punkterna under "Bygge och prov", "Migrationer och drift", "GitHub och CI" och "Miljö" kommer till stor del ur daterade lärdomar och blir därmed bindande. Hela den gamla texten ligger ordagrant i `docs/LESSONS-LOGG.md`.

## Öppna rester ur OVERLAMNING.md

Två punkter står öppna i listan och är inte kontrollerade mot dagens main: P2-uppföljningen av #450 (212) och den låga risken i `projekt_push_vantar` (#227). Provet av 310 är inaktuellt, eftersom 310 står i `i_drift`.
