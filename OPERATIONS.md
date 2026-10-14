# Project Zeus — Operations & systems

> **Underordnat `docs/ZEUS-UPPDRAG.md` (2026-10-14, B11).** Zeus är ett leveranssystem: uppdrag som Tobias beställt, idéer får föreslås och utredas inom budget, men inga egna projekt- eller byggstarter. Ett bygge kräver rådets utlåtande och Tobias uttryckliga godkännande. Hela Zeus har ett tak på 500 kr/mån. Där texten nedan säger annat är den historik och gäller inte.

Så fungerar driften och vem som gör vad. Skriven så att du (ägaren) nästan
aldrig behöver röra PowerShell.

## Vem gör vad

| System | Vad som bor där | Vem ändrar |
|---|---|---|
| **GitHub** (`Carneteg/Project-Zeus`, privat) | All kod, dokument, migrationer, adminsidan, lärdomsliggaren | Claude, direkt. Du pushar inte kod för hand |
| **Supabase** (projekt **Project Zeus**, ref `zxxxmxrhvhxpvgqebqhb`, Stockholm) | Databasen: uppdrag, händelser, godkännanden, schemaläggning, styrelsens portfölj, budgetliggare, intäktstrappa, Stripe-register, nödstoppet | Claude lägger migrationer. Du loggar bara in |
| **ChatGPT Sites** ("Zeus · Kommandobryggan") | **Adminytan och platsen för beslut**, källa i `sites-admin/` | ChatGPT (se `docs/SAMARBETE.md`) |
| **Vercel** (`project-zeus-admin`, `project-zeus-ship`) | Den gamla adminsidan (låses när Kommandobryggan klarar allt), och kajen där färdiga produkter blir publika | Auto-deploy vid varje push |
| **Din Windows-PC** | **Workern**: kör agenten som arbetar med filer, terminal, webbläsare och webben | Du: dubbelklicka `start-worker.bat` |

**Zeus rör bara ett Supabase-projekt.** Ditt Supabase-konto har flera andra
projekt som inte har med Zeus att göra. Workern vägrar starta om
`SUPABASE_URL` pekar på något annat än Project Zeus (`worker_v1_2.py`,
konstanten `ZEUS_SUPABASE_REF`), och ett test kontrollerar att inget annat
projekt-id förekommer i repot.

Det enda som måste ske lokalt är att **starta workern**: något måste köra på
din dator för att nå filer, terminal och webbläsare. Allt annat — kod,
databas, hosting — sköter Claude från molnet.

## Köra workern, utan kommandon

1. **En gång:** dubbelklicka `setup-once.bat` (installerar beroenden, skapar `.env`).
2. **En gång:** öppna `.env` i Anteckningar, fyll i raderna och spara:
   - `SUPABASE_URL` (redan ifylld — ändra den inte)
   - `SUPABASE_SERVICE_ROLE_KEY` — Supabase → Project Settings → API Keys.
     Den är hemlig: klistra aldrig in den i en chatt eller på GitHub
   - `ANTHROPIC_API_KEY` — console.anthropic.com → API keys
   - `STRIPE_KEY_REFRAIM_MAIN` — läsnyckeln för Refraim (se `docs/BOARD_OS.md`)
3. **Varje gång du vill att agenten ska arbeta:** dubbelklicka `start-worker.bat`.

**Hands-off:** dubbelklicka `install-autostart.bat` en gång. Då startar workern
av sig själv vid varje inloggning, hämtar ny kod själv och startar om sig själv
om den stannar (ångra med `uninstall-autostart.bat`). Datorn måste vara på och
inloggad.

När workern startar skriver den vilken `.env` den läste och vilka variabel*namn*
filen innehöll (aldrig värden), sin kodversion och raden `Förmågor: …`. Saknas
den raden kör du gammal kod — kör `update.bat` och starta om.

`.env` är git-ignorerad: nycklarna stannar på din PC och committas aldrig.

## Adminsidan

**Kommandobryggan:** `https://zeus-kommandobryggan.superisle32.chatgpt.site`
(ChatGPT Sites, privat). Här fattar du besluten. Källan speglas i
`sites-admin/` och ChatGPT sköter sidan.

Den gamla adminsidan `https://project-zeus-admin.vercel.app` fungerar tills
vidare mot samma data och låses när Kommandobryggan klarar allt den klarar.
Båda läser samma tabeller med samma behörighet (RLS), så ett beslut är
detsamma oavsett var du klickar.

- Logga in med e-post och lösenord (skapa användaren i Supabase →
  Authentication → Users → Add user, Auto Confirm på).
- **Portfölj:** styrelsens projekt, intäktstrappan, budgetmätaren, idétratten
  och din beslutskö — det som väntar på ditt klick.
- **Live:** när något körs ser du stegen och kan styra mitt i körningen.
- **Godkännanden, scheman, uppdrag, rapporter** och nödstoppet.

## Supabase-inloggning (en gång)

Authentication → URL Configuration → **Site URL** och **Redirect URL**.
Kommandobryggan använder lösenordsinloggning, som inte behöver någon
redirect. Inloggningslänk via mejl och lösenordsåterställning går till Site
URL: byt den till Kommandobryggans adress när Vercel-adminen låses.

## Vercel

`project-zeus-admin` är kopplat till `Carneteg/Project-Zeus` (gren `main`,
Root Directory `admin`). Varje push deployar om sidan. Root Directory måste
vara `admin` *före* första deploy, annars 404:ar bas-URL:en.

## Säkerhet i korthet

- Service role-nyckeln finns bara i din PC:s `.env`. Aldrig i frontend, aldrig committad.
- Publishable-nyckeln är säker i frontend; RLS gör att bara ditt konto kan läsa/skriva.
- Ingen service_role i någon webbsida, varken Kommandobryggan eller Vercel-adminen.
- Nödstoppet (`agent_workers.enabled`) kan slås av i Kommandobryggan eller med SQL;
  workern kontrollerar det mellan varje steg och avbryter ett pågående uppdrag.
- Lösenord, engångskoder och kortnummer blockeras av säkerhetsgrinden —
  de matas aldrig in och går inte att godkänna på distans.
- Taken (10 projekt, 500 kr per köp, 500 kr per månad för hela Zeus, 12 uppdrag per dag)
  ligger som databasspärrar som styrelsen inte kommer åt.
