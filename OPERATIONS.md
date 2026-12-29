# Project Zeus — Operations & systems

> **Underordnat `docs/zeus/AUTONOMI.md` (2026-11-05) och `docs/ZEUS-UPPDRAG.md`.** Zeus beslutar själv om interna saker inom taken, även projekt- och byggstarter (BK-A). Tobias ja krävs första gången per projekt och kategori när något involverar andra människor (BK-B). Nycklar, konton, destruktiv SQL, pengar ut från Tobias konto, nödstopp och höjning av totaltaket kräver alltid en människa (BK-C). Totaltaket är 5 000 kr i månaden för all förbrukning, även Zeus egen cell tills Tobias beslutar annat (`budget.manadstak_totalt_sek`, Tobias 2026-11-08; se [AUTONOMI.md](docs/zeus/AUTONOMI.md)). Undantagen från 2026-11-25 och kanon i [AGENTS.md](AGENTS.md) går före den här sammanfattningen. Där texten nedan säger annat är den historik och gäller inte.

Så fungerar driften och vem som gör vad. Skriven så att du (ägaren) nästan
aldrig behöver röra PowerShell.

## Vem gör vad

| System | Vad som bor där | Vem ändrar |
|---|---|---|
| **GitHub** (`Carneteg/Project-Zeus`, publikt sedan 2026-12-09) | All kod, tekniska dokument, migrationer, adminsidan, lärdomsliggaren. Affärsdokumenten ligger i det privata `Carneteg/Zeus-private` | Claude och Codex, via gren och PR enligt [ROLLER.md](docs/zeus/ROLLER.md). Du pushar inte kod för hand |
| **Supabase** (projekt **Project Zeus**, ref `zxxxmxrhvhxpvgqebqhb`, Stockholm) | Databasen: uppdrag, händelser, godkännanden, schemaläggning, styrelsens portfölj, budgetliggare, intäktstrappa, Stripe-register, nödstoppet | Claude (reserv Codex), genom driftflödet i [DRIFT.md](docs/zeus/DRIFT.md). Du loggar bara in |
| **Vercel** (`project-zeus-sites-admin`, "Zeus · Kommandobryggan") | **Adminytan och platsen för beslut**, källa i `sites-admin/` | Codex (reserv Claude) enligt [ROLLER.md](docs/zeus/ROLLER.md) |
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

## Kommandobryggan

https://project-zeus-sites-admin.vercel.app (Vercel-projektet `project-zeus-sites-admin`, rotmapp `sites-admin/`). Den driftsätts automatiskt vid varje push till main, men inte via Git från Zeus grenar `zeus/*`; deras PR:er förhandsvisas av `zeus-forhandsvisning.yml` (docs/cloud/VERCEL-FORHANDSVISNING.md). Logga in med e-post och lösenord. Versionen står längst ned.

## Adminsidan

**Kommandobryggan** (adressen står ovan) är platsen där du fattar besluten.
Den tidigare kopian på ChatGPT Sites är avvecklad sedan 2026-10-18.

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

- Service role-nyckeln finns bara i hemliga inställningar på servern (Supabase och GitHub Actions). Aldrig i frontend, aldrig committad, aldrig i en chatt. PC-workern som läste den ur `.env` togs bort 2026-10-29.
- Publishable-nyckeln är säker i frontend; RLS gör att bara ditt konto kan läsa/skriva.
- Ingen service_role i någon webbsida, varken Kommandobryggan eller Vercel-adminen.
- Nödstoppet (`agent_workers.enabled`) kan slås av i Kommandobryggan eller med SQL;
  workern kontrollerar det mellan varje steg och avbryter ett pågående uppdrag.
- Lösenord, engångskoder och kortnummer blockeras av säkerhetsgrinden —
  de matas aldrig in och går inte att godkänna på distans.
- Taken ligger som databasspärrar som styrelsen inte kommer åt: totaltaket 5 000 kr i månaden
  för hela Zeus (`budget.manadstak_totalt_sek`), 500 kr per köp (`boardos.max_kop_sek`), 10 projekt
  och 12 styrelseuppdrag per dag. Styrelsens köp stoppas dessutom när Zeus samlade förbrukning
  för månaden når `boardos.manadstak_sek`.
