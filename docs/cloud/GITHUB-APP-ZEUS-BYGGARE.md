# Guide: organisationen och appen "Zeus byggare" (steg 1b)

Den här guiden gäller för Tobias. Den tar ungefär 20 minuter. Claude ser aldrig nycklarna; de klistras bara in i GitHub.

Varje projekt får ett eget privat repo i en egen organisation, och appen kan bara nå den organisationen. Den kommer inte åt `Carneteg/Project-Zeus` eller dina andra repon.

## 1. Skapa organisationen (cirka 3 minuter)
1. Gå till github.com → din profilbild → **Your organizations** → **New organization**.
2. Välj **Free**.
3. Namnet ska vara till exempel `zeus-projekt`. Namnet `Carneteg` godtas inte av Zeus.
4. Välj att den tillhör ditt personliga konto och slutför.

## 2. Skapa appen (cirka 7 minuter)
1. Gå till organisationen → **Settings** → **Developer settings** → **GitHub Apps** → **New GitHub App**.
2. Fyll i:
   - **GitHub App name:** `Zeus byggare` (eller ett ledigt liknande namn).
   - **Homepage URL:** `https://github.com/Carneteg/Project-Zeus`
   - **Webhook:** avmarkera **Active**.
3. Under **Repository permissions** sätter du exakt detta och inget annat:
   - **Administration:** Read and write (behövs för att skapa projektets repo)
   - **Contents:** Read and write (behövs för att skriva byggets grenar)
   - **Metadata:** Read-only (sätts automatiskt)
4. Under **Where can this GitHub App be installed?** väljer du **Only on this account**.
5. Klicka **Create GitHub App**.
6. Notera **App ID** överst på sidan. Det är ett tal.
7. Längst ner, under **Private keys**, klickar du **Generate a private key**. En `.pem`-fil laddas ned.

## 3. Installera appen i organisationen (cirka 2 minuter)
1. I appens sidomeny väljer du **Install App** och installerar den på organisationen, till exempel `zeus-projekt`.
2. Välj **All repositories**. Organisationen innehåller bara projektens repon.

## 4. Lägg in nycklarna i Project-Zeus (cirka 3 minuter)
1. Gå till `Carneteg/Project-Zeus` → **Settings** → **Environments** → **zeus-cloud**.
2. Under **Environment variables** lägger du till `ZEUS_BYGGARE_APP_ID` med appens App ID.
3. Under **Environment secrets** lägger du till `ZEUS_BYGGARE_APP_KEY`. Klistra in hela innehållet i `.pem`-filen, inklusive raderna `-----BEGIN` och `-----END`.
4. Radera `.pem`-filen från datorn efteråt.

## 5. Vercel (cirka 3 minuter)
1. Gå till vercel.com → **Settings** → **Git** och installera Vercels GitHub-app på den nya organisationen, även här för **All repositories**.

## 6. Säg till Claude
Skriv organisationens namn i chatten, till exempel "organisationen heter zeus-projekt". Claude lägger det i beslutskön som en ändring av inställningen `projekt.github_org`. När du har sagt ja skapar Zeus projektens repon själv vid nästa provisionering, som körs varje timme.

## Vad som händer sedan
- När en byggplan godkänns skapar Zeus repot `zeus-projekt/<projekt>`. Repot är privat och får filen `ZEUS-PROJECT.json`, som binder det till projektet.
- Zeus skapar också ett Vercel-projekt kopplat till just det repot.
- Ett repo som redan finns och hör till ett annat projekt tas aldrig över.
- Varje körning får en ny nyckel som gäller i högst en timme. Nyckeln skrivs aldrig ut i loggar.

## Självbygget: appen i Zeus eget repo (migration 211)

Självbygget låter Zeus bygga små ändringar i sin egen kod som en PR i `Carneteg/Project-Zeus`. I dag mergar Zeus aldrig själv: du mergar genom att svara ja på frågan i beslutskön, och bara när CI är grön. Enligt [AUTONOMI.md](../zeus/AUTONOMI.md) (2026-11-05) är merge av egen kod BK-A; verkställaren som mergar själv byggs i fas 2, och fram till dess får Claude verkställa frågan utan ditt klick. Designen står i `docs/plan/SJALVBYGGE.md`.

### Varför projektvägen fortfarande nekar Carneteg
Projektvägen (`cloud/projektpr.py`, `installation_token` och databasens `zeus_projekt_repo_giltigt`) är oförändrad och nekar fortfarande `Carneteg` och `Project-Zeus`. Ett kundprojekt ska aldrig kunna hamna i Zeus repo, oavsett vad en order eller en inställning säger. Självbygget är en egen väg med egna spärrar:
- Bara Zeus egen cell (projektet "Zeus", raden med `sjalv` i `zeus_projekt_infra`) byggs där, och bara när inställningen `sjalvbygge.pa` är på (av från start).
- Nyckeln hämtas med `installation_token_sjalv` genom repots installation (`/repos/Carneteg/Project-Zeus/installation`) och gäller bara `Project-Zeus`, med Contents och Pull requests som mest. Den begär aldrig Administration eller Workflows.
- `cloud/sjalvvakt.py` tillåter bara `sites-admin/`, `docs/`, `cloud/` och `tests/`. Arbetsflöden, `.claude/`, migrationer, verkställaren i beslutskön, självbyggets egna filer, nycklar, `.env` och `requirements*.txt` nekas alltid, före push och i den slutliga diffen.
- Granskarens ja godkänner inte. I dag väntar ordern på ditt ja (ändras i fas 2 enligt [AUTONOMI.md](../zeus/AUTONOMI.md), där merge med granskarens ACK och grön CI är BK-A), och verkställaren mergar bara exakt den head som CI och granskaren godkände.

### Installera appen på Project-Zeus (cirka 5 minuter)
1. Gå till appens inställningar (organisationen → **Settings** → **Developer settings** → **GitHub Apps** → **Zeus byggare** → **Edit**).
2. Kontrollera **Repository permissions**: **Contents:** Read and write, **Pull requests:** Read and write, **Checks:** Read-only, **Commit statuses:** Read-only, **Metadata:** Read-only. Ändra inget annat.
3. Appen ägs av organisationen och kan bara installeras där. För att installera den på ditt konto väljer du under **Where can this GitHub App be installed?** **Any account** och sparar. Zeus begär bara nycklar för installationer vars konto är `Carneteg` (självbygget) eller projektens organisation (projekten); andra installationer används aldrig.
4. Öppna appens publika sida (**Public page** i sidomenyn) → **Install** → välj kontot `Carneteg`.
5. Välj **Only select repositories** och bara `Project-Zeus`. Välj aldrig **All repositories** här.
6. Inga nya nycklar behövs: `ZEUS_BYGGARE_APP_ID` och `ZEUS_BYGGARE_APP_KEY` i miljön `zeus-cloud` används även av självbygget.

### Skydda main (rekommenderas, cirka 3 minuter)
Installationen på Project-Zeus får appens alla rättigheter, även de som provisioneringen av projekt behöver. Zeus kod begär aldrig mer än Contents och Pull requests för självbygget, men den hårda gränsen är regeln för main:
1. `Carneteg/Project-Zeus` → **Settings** → **Rules** (eller **Branches**) → regel för `main`.
2. Kräv en pull request före merge och att CI-kontrollerna **Kontrakt** är gröna.
3. Ge inte appen **Zeus byggare** rätt att gå förbi regeln (bypass).

### Slå på självbygget
1. Aktivera projektet "Zeus" i Kommandobryggan (bara du kan aktivera ett projekt).
2. Godkänn en byggplan för cellen i beslutskön. Delarnas sökvägar måste ligga under `sites-admin/`, `docs/`, `cloud/` eller `tests/`.
3. Be Claude lägga en ändring av inställningen `sjalvbygge.pa` till på i beslutskön. Cellens byggbudget är `sjalvbygge.budget_sek` (500 kr).
4. När en PR är klar får du frågan "Merga Zeus självbygge" i beslutskön. Ja mergar efter grön CI; nej underkänner delen och Zeus gör en rättning med din kommentar.
