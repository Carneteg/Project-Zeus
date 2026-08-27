# Pilotpaket — AI growth system som tjänst

*Internt underlag för ägaren. Skickas inte som det är — det är manus och
prislapp inför samtalet med den första pilotkunden.*

## Vem piloten är för

Ett småföretag i en smal nisch (start: lokal redovisningsbyrå, 3–20
anställda) som saknar egen marknadsfunktion, har leads som rinner ut i
sanden och vet om det. Helst via ditt befintliga nätverk — piloten säljs
på förtroende, inte på annonser.

## Vad kunden får

1. **Prioriterad uppföljningskö varje vecka** — deras leads in, en
   granskningskö ut: vem, varför, i vilken ordning.
2. **Färdiga utkast** — personligt uppföljningsmejl + ett innehållsutkast
   per lead, skrivna mot deras erbjudande och ton, klara att redigera
   och skicka från deras egen mejl.
3. **Människan bestämmer** — inget skickas av systemet, någonsin. Det är
   inte en begränsning utan säljargumentet: AI som föreslår, du beslutar.

## Vad kunden gör

Levererar leads som CSV (eller en enkel lista — vi konverterar), svarar
på tio frågor om erbjudande och ton (fyller offer-context), och lägger
15 minuter i veckan på att granska kön.

## Pris

- **Pilot, 4 veckor: 5 000 kr** fast. Mål: bevisa att kön sparar tid och
  fångar leads som annars tappats. Utvärdering vecka 4 mot de kriterier
  vi sätter dag 1 (t.ex. "alla leads uppföljda inom 5 arbetsdagar").
- **Därefter: 5 000–10 000 kr/mån** beroende på volym, med en månads
  uppsägning. Höj aldrig priset i pilotsamtalet — sälj utvärderingen.

## Demo-manus (10 minuter)

1. Öppna `leads-example.csv` — "så här enkelt är formatet".
2. Kör `python run.py --ai` framför kunden. Peka på raderna medan kön
   byggs: poäng, motivering, utkast.
3. Öppna `review-queue.csv` i Excel. Läs ETT uppföljningsutkast högt —
   det är demons hela poäng: "det här skulle du kunna skicka om fem
   minuter, och det är skrivet mot ditt erbjudande, inte en mall".
4. Visa ett avvisat lead och skälet — "systemet säger också nej, det är
   därför du kan lita på dess ja".
5. Avsluta med kontrollfrågan, inte ett säljtryck: "skulle en sådan här
   kö en gång i veckan förändra hur ni jobbar med uppföljning?"

## GDPR, sagt enkelt och sant

Kundens leads behandlas lokalt på vår maskin och skickas enbart till
OpenAI:s API för att skriva utkasten; de lagras inte i någon molndatabas
hos oss och läggs aldrig i något register. Vid pilotslut raderas kundens
CSV-filer. (Ska piloten skala till fler kunder behövs personuppgifts-
biträdesavtal och en riktig lagringsdesign — det är ett medvetet
efter-piloten-problem.)

## Vad som INTE ingår i piloten

Utskick, CRM-integration, dashboard, flera användare, garantier om
resultat. Varje "kan den inte också..." under piloten skrivs upp på en
lista och prissätts efteråt.
