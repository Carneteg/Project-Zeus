# Project Zeus

En fabrik som ska hitta, bygga och sälja produkter åt ägaren — driven av en
styrelse (Board OS) som sköter portföljen själv, med ägarens klick kvar på
allt som lämnar maskinen, binder honom eller rör pengar.

**Privat projekt. Publicera inget härifrån, forka inte publikt, dela aldrig
nycklar eller skärmdumpar.** (`Carneteg/cc-dashboard` är publikt — inget
innehåll härifrån får hamna där.)

## De tre lagren

| Lager | Vad | Var |
|---|---|---|
| **Händerna** | Agenten som styr Windows: fönster, klick, tangentbord, webbläsare, terminal, filer — bakom en semantisk säkerhetsgrind | `desktop_agent_v1_2.py`, `safety_v2.py`, `browser_controller.py`, `mcp_client.py` |
| **Styrningen** | Board OS: sex platser analyserar, debatterar, röstar och driver max 10 projekt; taken ligger som databastriggers | `supabase/migrations/025–031`, `worker_v1_2.py` (board-ops) |
| **Mätningen** | Intäktstrappan mot verifierad nettovinst, budgetliggare, träffsäkerhet mot styrelsens prognoser | `supabase/migrations/028`, `admin/index.html` |

## Layout

| Path | Syfte |
|---|---|
| `desktop_agent_v1_2.py` | Agentloopen (OBSERVE→REASON→ACT→VERIFY), verktygen, oberoende verifiering, live-styrning |
| `safety_v2.py` | Semantisk säkerhetsgrind: GREEN / RED (kräver godkännande) / BLOCKED (aldrig, inte ens med godkännande) |
| `worker_v1_2.py` | Hämtar uppdrag ur Supabase, kör agenten, relayar godkännanden, rapporterar kostnad och förmågor |
| `browser_controller.py` | Persistent Chromium (Playwright), text-/etikettbaserad interaktion |
| `mcp_client.py` | Stdlib-MCP-klient; når bara hostade https-servrar ägaren registrerat |
| `admin/index.html` | Kommandobryggan: portfölj, beslutskö, cockpit, fynd, scheman, godkännanden |
| `ship/` | Enda publika ytan (eget Vercel-projekt). `products/` serveras aldrig |
| `supabase/migrations/` | Hela kontrollplanet som SQL — taken och spärrarna bor här, inte i Python |
| `tests/` | `python -m unittest discover tests` |
| `archive/v1.0-v1.1/` | Frysta kontrollpunkter (v0.19, v1.0-agenten, `safety.py`, v1.1-workern, v1.1-handoffen). Historik — körs inte |

## Köra (Windows)

Första gången: dubbelklicka `setup-once.bat`, lägg nycklarna i `.env`.
Sedan: **dubbelklicka `start-worker.bat`** — den hämtar ny kod själv.

Workern skriver vid start vilken `.env` den läste och vilka variabel*namn*
den innehöll (aldrig värden), sin kodversion, och sina förmågor. Saknas
raden `Förmågor: …` kör du gammal kod.

Nödstopp, även mitt i ett uppdrag: slå av workern i admin, eller
`update agent_workers set enabled = false where name = 'tobias-pc-1';`

Full genomgång: `OPERATIONS.md`.

## Doktrin och dokument

- `docs/BOARD_OS.md` — styrelsens stadga: mandat, grindar, tak, trappa, Stripe
- `docs/LESSONS.md` — bindande arbets- och säkerhetsregler, läses före varje uppdrag
- `docs/ROADMAP.md` — vision och säkerhetscharter
- `docs/TODO.md` — vad som faktiskt väntar, på ägaren och på bygget
- `docs/SHIPPING.md` — hur något blir publikt

## Status

Maskineriet är byggt och testat mot testdata och databasspärrar. **Det har
ännu inte körts skarpt:** workern har inte varit igång sedan 2026-08-28,
portföljen är tom, och ingen krona är verifierad. Nästa steg står i
`docs/TODO.md`.
