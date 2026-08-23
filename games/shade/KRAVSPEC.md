# Nightfall Hollow — Kravspecifikation v1.0

**Projekt:** Co-op skräcköverlevnad med progressionslager, Roblox
**Datum:** 2026-08-21
**Status:** Utkast för första bygge
**Byggmetod:** Roblox Studio + Claude (via Zeus/Rojo — se not nedan)

> NOT (2026-08-23): Detta dokument är den STYRANDE specen för spelet
> (arbetsnamn i repot: "shade"-mappen; spelets namn: **Nightfall Hollow**).
> Den ursprungliga specen angav bygge via en Roblox Studio-MCP. Vi bygger i
> stället via Zeus + Rojo: Claude skriver Luau i repot → Rojo synkar in i
> Studio. Samma mål (Claudes kod → Studio), admin-styrt, ingen copy-paste.
> Systemlistan i sektion 6 är den kanoniska byggordningen och ersätter den
> grövre 5A/5B/5C-skissen i BUILD_PLAN.md.

---

## 1. Projektöversikt

| Post | Värde |
|---|---|
| Genre | Co-op skräck / överlevnad med tycoon-progression |
| Sällskapsstorlek | 4 spelare (fallback: solo möjligt) |
| Sessionslängd, mål | 12–18 minuter |
| Målplattform | Mobil först, PC sekundärt |
| Målgrupp | 10–16 år, engelskspråkig primärt |
| Differentiering | Progression som består mellan sessioner |

**Positionering:** Du och tre andra överlever natten i en by som minns vad ni
gjorde förra gången.

**Vad vi INTE bygger:** öppen värld, PvP, gacha, byteshandel, valuta med
utbytesvärde.

## 2. Kärnloop
Sessionsloop (12–18 min): Lobby 60s → Utforskning 4–6 min → Skymning 2 min →
Natt 5–8 min (entiteten jagar; nedslagen/återuppliv) → Gryning eller död
(utbetalning) → Retur till hub (bygg/uppgradera).
Metaloop: Samla → uppgradera hubben → lås upp verktyg → överlev längre.
**Kritisk regel:** framsteg går ALDRIG förlorade vid död.

## 3. Progressionskurva
| Nivå | Tid | Upplåsning | Syfte |
|---|---|---|---|
| 1–3 | Session 1 | Lykta, grundverktyg | D1-retention |
| 4–8 | Session 2–5 | Barrikader, karta 2 | Vana |
| 9–15 | Session 6–15 | Tredje entiteten, co-op-verktyg | Dag-3-väggen |
| 16–25 | Session 16–40 | Prestige-kosmetika, svårighetsgrader | Långtid |
| 26+ | Löpande | Säsongsinnehåll | Live ops |

Regel: minst en synlig upplåsning per session de första fem sessionerna.

## 4. Ekonomi (Ember — INTE utbytbar mot Robux)
Intjäning: Överlevd natt 100 · Död 40 · Resurser 5–80 · Daglig första +50.
Kostnad: Tier1 150 · Tier2 400 · Tier3 1 200 · Tier4 3 500.
Tier 3 är där betalningsviljan uppstår.

## 5. Monetisering (Roblox-compliant)
Game passes: Ember Lantern 49R$ · Deep Pockets 149R$ · Hollow VIP 499R$ ·
Founder's Pack 999R$.
Developer products: Revive-token 25R$ (max 2/session) · Ember 500 79R$ ·
Ember 2000 249R$.
Övrigt: Private server 100R$/mån · Rewarded video (tillfällig VIP) ·
Premium payouts.
**Förbjudet:** Robux som pris, loot boxes, byteshandel av värde, Robux-
utbetalning till spelare, group payout för deltagande.

## 6. Systemlista i byggordning (KANONISK)

### MVP (mål: spelbart, mätbart)
| # | System | Beroende | Anteckning |
|---|---|---|---|
| 1 | Kartblock, en by | — | Cube 3D för props |
| 2 | Spelarkontroller + lykta | 1 | Ljusradie = kärnmekanik |
| 3 | Dag/natt-cykel med timer | 1 | Driver sessionen |
| 4 | Resursinsamling | 2 | Pickup-noder |
| 5 | Entitets-AI, en typ | 3 | Pathfinding + jaktläge |
| 6 | Nedslagen/återuppliv | 5 | Co-op-beroendet |
| 7 | Sessionsutbetalning | 4 | Ember till spelaren |
| 8 | **DataStore-persistens** | 7 | **Högsta risken. Bygg noggrant.** |
| 9 | Hub med tre uppgraderingar | 8 | Metaloopen syns |
| 10 | Analytics-events | Alla | Se sektion 8 |

**Publicera efter #10.** Inte tidigare, inte senare.

### v1.1 (efter första mätfönstret)
11 Andra entiteten · 12 Game passes 1–3 · 13 Rewarded video ·
14 Andra kartområdet · 15 Dagliga uppdrag.

## 7. Teknisk risklista
- DataStore-fel → tappade framsteg → session-locking, retry, backup-key.
- Klientsidig logik → exploits → ALL ekonomi validerad serversidigt.
- Entitets-AI för dyr → lagg → enkel pathfinding, uppdatera var 0,3 s.
- För få spelare → tomma sessioner → solo-läge fallback från dag 1.
- Mobilprestanda → 60 % av trafiken → testa på mobil varje bygge.

## 8. Mätplan
Events från dag 1: session_start, session_end, upgrade_purchased, purchase,
death, churn_point (fält enligt originalspec).
Beslutskriterier (grönt / gult / rött→lägg ner):
- D1-retention >30 / 20–30 / <20
- D7-retention >10 / 5–10 / <5
- Snittsession >12 / 8–12 / <6 min
- Konvertering betalande >2 / 0,8–2 / <0,8 %
- CCU v6 organiskt >150 / 40–150 / <25
- Robux/DAU >1,5 / 0,4–1,5 / <0,4
Mätfönster: vecka 3 (justera), vecka 6 (fortsätt eller döda). Inga
känslobeslut.

## 9. Byggregler för AI
1. Ett system per uppdrag. Aldrig "bygg hela spelet".
2. Testa innan klart-rapport.
3. All ekonomi-/progressionslogik i ServerScriptService — sägs explicit.
4. Efter varje system: spela själv i tre minuter.

## 10. Öppna frågor
- Entitetens visuella identitet (hook i thumbnail) — innan #5.
- Namn: är "Nightfall Hollow" sökbart/ledigt — innan publicering.
- Vem sitter i Studio — SagaAberg (dotterns konto, Tobias kontrollerar). ✅
- Budget för creator-outreach vid vecka 6 — innan andra mätfönstret.

## 11. Ej i v1
Byteshandel, PvP, röstchatt, kartredigerare, säsongspass — v2, ej före
mätfönster 2 grönt.
