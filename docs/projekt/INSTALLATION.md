# Projekt: det Tobias gör en gång (steg 2–5)

Koden finns:
- migration 081–084;
- Edge Functions `publicera`, `stripe` och `stripe-webhook`;
- `projekt.py` och workerns projektuppdrag.

När du har godkänt en idé med "Publicera" och en byggbudget bygger Zeus själv, inom budgeten. Det finns ingen knapp att trycka på.

Klistra aldrig in en nyckel i en chatt.

## 1. Repot och domänen
1. Skapa ett **privat** GitHub-repo, `Carneteg/zeus-produkter`, med en tom README på main.
2. Klona det på workerns dator och lägg in sökvägen i workerns `.env`:
   ```
   ZEUS_PRODUKTER_REPO=C:\zeus\zeus-produkter
   ```
   Workern pushar med datorns vanliga git-inloggning, som för project-zeus.
3. Köp en domän för projekten, till exempel `zeusprodukter.se`. Lägg in en DNS-post `*` (CNAME) som pekar på `cname.vercel-dns.com`. Fyll i inställningen `projekt.doman`.

## 2. Vercel
1. Installera Vercels GitHub-app och ge den åtkomst till `zeus-produkter`.
2. Skapa en åtkomsttoken under Vercel → Account Settings → Tokens. Spara den på nyckelsidan som **Vercel** för arbetsytan zeus.
3. Ligger projekten i ett team: fyll i inställningen `projekt.vercel_team` (team_...).

Zeus skapar sedan ett Vercel-projekt per mapp. Första gången får projektet adressen `zeus-<mapp>.vercel.app`, och efter första lyckade deployen `<mapp>.<din domän>`.

## 3. Stripe (för mandatet "Sälja")
1. Skapa en **begränsad nyckel** i Stripe med skrivrätt för Products, Prices, Payment Links och Webhook Endpoints, och läsrätt för resten. Inga utbetalningar och inga återbetalningar.
2. Spara den på nyckelsidan som **Stripe** för arbetsytan zeus.

Zeus skapar webhooken själv första gången. Signeringshemligheten går direkt till Vault, och ingen ser den. Betalningar blir verifierade intäkter i Kommandobryggan. Utbetalningar går till ditt konto via Stripe, och återbetalningar gör du själv.

## 4. Annonser (för mandatet "Köpa annonser")
Zeus bokar annonser mot annonsbudgeten, och databasen stoppar allt över budgeten. Köpet hos plattformen (Google Ads, Meta) byggs när du har skapat annonskonton med ett kontotak. Det är del B.

## 5. Driftsättning (Claude gör det när du säger till)
- Tobias kör 081–084 i SQL-editorn. Claude kontrollerar i drift och kör `zeus_selftest_projektbygge` och `zeus_selftest_forsaljning`.
- Edge Functions:
  - `publicera` och `stripe` driftsätts med JWT;
  - `stripe-webhook` driftsätts utan JWT, eftersom signaturen prövas i databasen.
- Workern startas om, så att den läser `ZEUS_PRODUKTER_REPO` och tar uppdrag från arbetsytan projekt.

## Vad som skyddar
- **Bara inom mandatet:** "Publicera" krävs för bygge, "Organiskt" för marknadsföring, "Sälja" för betallänkar och "Köpa annonser" för annonser.
- **Budgeten:** projektets byggbudget är taket. Varje uppdrag har en egen budget (`projekt.uppdrag_budget_sek`), och högst ett uppdrag per projekt och dygn skapas (`projekt.uppdrag_per_dygn`).
- **Zeus tak:** projektens kostnader räknas inte mot Zeus tak på 500 kr, utan ligger i arbetsytan projekt.
- **Mappen:** Zeus skriver bara i projektets mapp. Workern stoppar filer med nycklar och filer över 2 MB.
- **Uppföljning:** veckorapporten (söndag) föreslår stopp när byggbudgeten nästan är slut utan intäkter. Du pausar med en knapp, och då stoppas allt i projektet.
