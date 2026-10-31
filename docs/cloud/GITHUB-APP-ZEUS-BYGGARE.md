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
