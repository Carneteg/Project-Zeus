# Project Zeus

> **Underordnat `docs/ZEUS-UPPDRAG.md` (2026-10-14, B11).** Zeus är ett leveranssystem: uppdrag som Tobias beställt, idéer får föreslås och utredas inom budget, men inga egna projekt- eller byggstarter. Ett bygge kräver rådets utlåtande och Tobias uttryckliga godkännande. Hela Zeus har ett tak på 500 kr/mån. Där texten nedan säger annat är den historik och gäller inte.

Ett leveranssystem: Tobias beställer, rådet utvärderar och Tobias godkänner.
Först därefter bygger Zeus och levererar på en egen gren med commit och gröna
tester. Ägarens klick finns kvar på allt som lämnar maskinen, binder honom
eller rör pengar.

**Privat projekt. Publicera inget härifrån, forka inte publikt, dela aldrig
nycklar.** Inget innehåll härifrån får hamna i ett publikt repo.

## De tre lagren

| Lager | Vad | Var |
|---|---|---|
| **Händerna** | Agenten: filer, terminal, webbläsare, webben — bakom en semantisk säkerhetsgrind. Ingen skärm, inget skrivbord | `desktop_agent_v1_2.py`, `safety_v2.py`, `browser_controller.py` |
| **Styrningen** | Board OS: sex platser analyserar, debatterar, röstar och driver max 10 projekt; taken ligger som databastriggers | `supabase/migrations/025–031`, `worker_v1_2.py` (board-ops) |
| **Mätningen** | Intäktstrappan mot verifierad nettovinst, budgetliggare, träffsäkerhet mot styrelsens prognoser | `supabase/migrations/028`, `sites-admin/index.html` |

## Layout

| Path | Syfte |
|---|---|
| `desktop_agent_v1_2.py` | Agentloopen (OBSERVE→REASON→ACT→VERIFY), de 19 verktygen, oberoende verifiering, live-styrning |
| `safety_v2.py` | Semantisk säkerhetsgrind: GREEN / RED (kräver godkännande) / BLOCKED (aldrig, inte ens med godkännande) |
| `worker_v1_2.py` | Hämtar uppdrag ur Supabase, kör agenten, relayar godkännanden, rapporterar kostnad och förmågor |
| `browser_controller.py` | Persistent Chromium (Playwright), text-/etikettbaserad interaktion |
| `sites-admin/index.html` | Kommandobryggan i ChatGPT Sites, ägarens adminyta: portfölj, beslutskö, cockpit, rapporter, scheman, godkännanden |
| `admin/index.html` | Den gamla Vercel-adminen, samma funktioner. Låses när Kommandobryggan klarar allt |
| `products/elprisjamforelse/` | Projekt 1: elprisdata, kalkylator, granskad AI-text och sajtbygge (publicerar inget) |
| `docs/SAMARBETE.md` | Vem gör vad (ägaren, ChatGPT, Claude, Board OS), reglerna och passloggen |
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

## Renodlingen 2026-10-10

Allt som inte tjänade idén *agenterna skapar affär, följer budget,
maximerar vinst* är borta: skrivbordsstyrningen och skärmdumparna,
scouten med sitt källregister, minnet, skills-kanalen, MCP-klienten,
YouTube- och Instagram-uppslagen, mejlnotiserna, nio admin-mallar och sex
admin-kort. Agenten gick från 34 verktyg till 19 och från 2 801 till
1 488 rader; workern från 1 614 till 1 103; admin från 2 058 till 1 431.

Kvar: styrelsen som driver portföljen, budgetliggaren med sina tak,
intäktstrappan, Stripe-inläsningen, och de händer som behövs för att
bygga och sälja — filer, terminal, webbläsare, webben.

## Status

Maskineriet är byggt och testat mot testdata och databasspärrar. **Det har
ännu inte körts skarpt:** workern har inte varit igång sedan 2026-08-28,
portföljen är tom, och ingen krona är verifierad. Nästa steg står i
`docs/TODO.md`.
