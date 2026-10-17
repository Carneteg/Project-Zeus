# Utskick: det Tobias gör en gång

Koden finns: migration 079/080, Edge Functions `utskick`, `utskick-svar` och `avregistrera`, och SCB-adaptern `scb.py`. Inget mejl går iväg förrän stegen nedan är klara **och** du har granskat kampanjen i Kommandobryggan.

Klistra aldrig in en nyckel eller ett certifikat i en chatt.

## 1. Utskicksdomän och brevlådor (ca 100–200 kr/år plus 30–70 kr/mån per brevlåda)
1. Köp en separat domän för utskick, till exempel `ditt-varumarke-kontakt.se`. Använd aldrig huvuddomänen.
2. Skapa 1–2 brevlådor på domänen hos en e-postleverantör, till exempel `tobias@ditt-varumarke-kontakt.se`.
3. Lägg in SPF, DKIM och DMARC för domänen. Instantly visar exakt vilka DNS-poster som behövs när du kopplar in brevlådan.

## 2. Instantly (ca 38–47 $/mån, Growth)
1. Skapa kontot och koppla in brevlådorna. Låt uppvärmningen gå i 2–3 veckor innan första utskicket.
2. Skapa en API-nyckel (API v2) med behörighet för kampanjer, leads, mejl, webhooks och block list.
3. Spara nyckeln på nyckelsidan i Kommandobryggan med leverantören **Instantly** och arbetsytan zeus. Tryck sedan på "Kontrollera igen".
4. Fyll i inställningen `utskick.instantly_konton` med brevlådorna, kommaseparerade.

Webhooken behöver du inte skapa. Edge Function `utskick` registrerar den själv första gången, med ett hemligt huvud som migrationen har skapat i Vault.

## 3. SCB:s företagsregister (gratis)
1. Skriv till scbforetag@scb.se. Ange Refraim AB och organisationsnumret och be om åtkomst till API:t för företagsregistret. Godkänn användarvillkoren.
2. Du får ett certifikat (.pfx) och ett lösenord. Gör om certifikatet till PEM-filer på workerns dator. Lösenordet anger du när kommandot frågar:
   ```
   openssl pkcs12 -in scb.pfx -clcerts -nokeys -out scb-cert.pem
   openssl pkcs12 -in scb.pfx -nocerts -nodes -out scb-key.pem
   ```
   Skydda filerna så att bara ditt konto kan läsa dem.
3. Lägg in sökvägarna i workerns `.env`:
   ```
   ZEUS_SCB_CERT=C:\zeus\scb-cert.pem
   ZEUS_SCB_KEY=C:\zeus\scb-key.pem
   ```
4. Fyll i inställningen `utskick.scb_bas_url` med den adress SCB anger, till exempel `https://privateapi.scb.se/nv0101/v1/sokpavar`.
5. Säg till Claude. SCB:s nya API kom i september 2026, så fältnamnen i `scb.py` kontrolleras mot SCB:s fältlista innan första riktiga hämtningen.

## 4. Driftsättning

**Klart 2026-10-17:** Edge Functions `utskick` (med JWT), `utskick-svar` och `avregistrera` (utan JWT) är driftsatta, och nyckelkontrollen kan kontrollera Instantly. Utan Instantly-nyckel och avsändarkonton gör de ingenting. Kvar när 1–3 är klara:
- Tobias kör 079 och 080 i SQL-editorn. Claude kontrollerar i drift och kör `zeus_selftest_utskick_leverans`.
- Edge Functions driftsätts:
  - `utskick`, med `verify_jwt` på (bara exekveraren anropar den);
  - `utskick-svar` och `avregistrera`, med `verify_jwt` av. Instantly och mottagarna har ingen JWT, och huvudet respektive signaturen prövas i databasen.
- Provutskick till din egen jobbadress. Kontrollera att avregistreringslänken lägger adressen på spärrlistan, och att ett svar syns som en rad i "Svar att hantera".

## Vad som skyddar
- Bara juridiska personer. Enskilda firmor och personnummer nekas i både SCB-adaptern och databasen.
- Bara allmänna adresser (info@, kontakt@ ...) på företagets egen domän när adressen kommer från webbplatsen.
- Varje mejl har avsändare, postadress, avregistrering och en länk till integritetsinformationen.
- Spärrlistan töms aldrig. Avregistrering, studs och "unsubscribe" i Instantly spärrar adressen direkt.
- Dagstak per kampanj, budget i mandatet, och du granskar första omgången. Pausa stoppar allt.
- Ett svar stoppar uppföljningarna direkt. Du svarar själv i Instantly; Zeus svarar aldrig automatiskt.
