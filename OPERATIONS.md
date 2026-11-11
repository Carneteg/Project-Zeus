# Project Zeus — Operations & systems

> **Underordnat `docs/zeus/AUTONOMI.md` (2026-11-05) och `docs/ZEUS-UPPDRAG.md`.** Zeus beslutar själv om interna saker inom taken, även projekt- och byggstarter (BK-A). Tobias ja krävs första gången per projekt och kategori när något involverar andra människor (BK-B). Nycklar, konton, destruktiv SQL, pengar ut från Tobias konto, nödstopp och höjning av projektens totaltak (2 500 kr/mån) kräver alltid en människa (BK-C). Zeus egen cell har inget penningtak (Tobias 2026-11-05, genomförs i migration 235). Där texten nedan säger annat är den historik och gäller inte.

Så fungerar driften och vem som gör vad. Skriven så att du (ägaren) nästan
aldrig behöver röra PowerShell.

## Vem gör vad

| System | Vad som bor där | Vem ändrar |
|---|---|---|
| **GitHub** (`Carneteg/Project-Zeus`, privat) | All kod, dokument, migrationer, adminsidan, lärdomsliggaren | Claude, direkt. Du pushar inte kod för hand |
| **Supabase** (projekt **Project Zeus**, ref `zxxxmxrhvhxpvgqebqhb`, Stockholm) | Databasen: uppdrag, händelser, godkännanden, schemaläggning, styrelsens portfölj, budgetliggare, intäktstrappa, Stripe-register, nödstoppet | Claude lägger migrationer. Du loggar bara in |
| **ChatGPT Sites** ("Zeus · Kommandobryggan") | **Adminytan och platsen för beslut**, källa i `sites-admin/` | ChatGPT (se `docs/SAMARBETE.md`) |
| **Vercel** (`project-zeus-admin`, `project-zeus-ship`) | Den gamla adminsidan (låses när Kommandobryggan klarar allt), och kajen där färdiga produkter blir publika | Auto-deploy vid varje push |
| **GitHub Actions** (`zeus-cloud-run.yml`) | **Molnexekveraren**: kör agenten för ett uppdrag i taget, alltid med koden på `main` | Svepet i databasen begär körningarna (172). Ingen dator behöver vara på |

**Zeus rör bara ett Supabase-projekt.** Ditt Supabase-konto har flera andra
projekt som inte har med Zeus att göra. Workern vägrar starta om
`SUPABASE_URL` pekar på något annat än Project Zeus (`worker_v1_2.py`,
konstanten `ZEUS_SUPABASE_REF`), och ett test kontrollerar att inget annat
projekt-id förekommer i repot.

Ingenting behöver ske lokalt. Sedan 2026-10-28 kör Zeus i molnet: svepet i
databasen begär en GitHub Actions-körning för nästa uppdrag (migration 172).
PC-workern och dess startfiler (`start-worker.bat`, `install-tjanst.bat` med
flera) togs bort ur repot 2026-10-29. Nycklarna ligger i Supabase Vault och i
GitHub-miljön `zeus-cloud`, aldrig i repot.

**Självgående drift (migration 066):** Claude sköter driften utan att du behöver agera.
- Claude anropar `zeus_drift(...)` direkt i databasen och kan:
  - avbryta uppdrag;
  - avfärda uppdrag i felkön;
  - köra om ett bygge du redan har godkänt, inom godkännandets återstående budget;
  - skicka driftkommandon till workern: `status`, `stada_arbetskopior`, `hamta_kod`, `starta_om`.
- Allt loggas i `zeus_drift_logg`.
- Godkännanden och nya pengar är fortfarande ditt klick i Kommandobryggan. Claude kan inte godkänna, ändra budget eller svara på ett godkännande.

## Edge functions

Deployas automatiskt efter merge av `zeus-edge-deploy.yml` (miljön `zeus-edge-deploy` med den egna nyckeln `SUPABASE_EDGE_DEPLOY_TOKEN`), en åt gången, men först när Tobias har satt repo-variabeln `ZEUS_EDGE_DEPLOY` till `pa` och migration 239 är i drift. Att stänga av: ta bort variabeln eller sätt den till något annat. Flödet: ändringsdetektering, `deno test`, migrationerna i `supabase/functions/<namn>/kraver.json`, nödstoppet, rökprov och återställning med larm. Regler i `scripts/edge_deploy.py`. För hand: kör workflowet med funktion och commit för att återställa en äldre version. Funktioner som når andra människor (`"manniska": true`, golvet `MANNISKA` i skriptet, och allt som importerar `_shared/instantly.ts`, `stripe.ts` eller `vercel.ts`) deployas bara efter ditt ja på frågan "BK-B: deploy av <funktion> väntar på ditt ja", som gäller exakt en commit. `nyckelkontroll` deployas aldrig av workflowet (BK-C); en ändring ger frågan "BK-C: deploy av nyckelkontroll kräver en människa", och en människa deployar med Supabase CLI. En funktion utan `kraver.json` (`jev-prova`, `marknadsdata`) och en funktion som inte finns i drift deployas aldrig av workflowet.

## Kommandobryggan

https://project-zeus-sites-admin.vercel.app (Vercel-projektet `project-zeus-sites-admin`, rotmapp `sites-admin/`). Den driftsätts automatiskt vid varje push till main, men inte via Git från Zeus grenar `zeus/*`; deras PR:er förhandsvisas av `zeus-forhandsvisning.yml` (docs/cloud/VERCEL-FORHANDSVISNING.md). Logga in med e-post och lösenord. Versionen står längst ned.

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
