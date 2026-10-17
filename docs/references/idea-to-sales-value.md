# GitHub-referenser mot Zeus uppdrag v2.0

Granskning av ChatGPT, 2026-10-17. Bedömning från projektens egna README/licensbeskrivningar och Zeus styrande uppdrag. Detta är urval för vidare kodgranskning, inte verifierad integration, besparing eller tillstånd att införa nya drifttjänster.

## Nya kandidater

| Projekt | Belagd funktion | Förslag för Zeus | Prioritet och begränsning |
| --- | --- | --- | --- |
| [React Email](https://github.com/resend/react-email) | React-/TypeScript-komponenter som renderas till HTML-mejl, oberoende av sändleverantör. MIT enligt repo. | Återanvändbara mallar för onboarding, leveransbesked och kundkommunikation i godkända produkter. | Hög för första produkt som behöver mejl. Är ingen sändtjänst; ersätter inte utskicksmandat, avregistrering eller leverantörens villkor. Välj stabil version, inte automatiskt standardgrenen canary. |
| [Stripe Checkout subscription sample](https://github.com/stripe-samples/checkout-single-subscription) | Officiellt pedagogiskt exempel på Checkout/Billing, testbetalningar och webhooks. MIT enligt repo. | Jämför befintlig Stripe-integration med officiellt exempel när en produkt ska sälja abonnemang. | Hög som kontrollunderlag, inte som ny betalplattform. Exemplet är inte en komplett produktionslösning och motiverar inte omskrivning av befintlig fungerande kod. |
| [Umami](https://github.com/umami-software/umami) | Webb-, kampanj- och konverteringsanalys. MIT enligt repo. Självdrift kräver Node och PostgreSQL. | Mät besök, CTA, checkout-start och koppla verifierade betalningar till projektets uppföljning utan dubbelräkning. | Medel; hög när första sajten har trafik. Inför inte ytterligare databas/drift innan kostnad och befintliga mätmöjligheter jämförts. Trafik och klienthändelser är inte verifierad intäkt. |
| [Medusa](https://github.com/medusajs/medusa) | Handelsmoduler och ramverk för mer komplex handel. MIT-kärna, separat Enterprise-licens enligt repo. | Möjlig produktgrund för en framtida idé med avancerad katalog, orderflöde eller marknadsplats. | Avvakta. För stort som gemensam Zeus-komponent utan konkret krav som befintligt Stripe-flöde inte löser. |
| [Novu](https://github.com/novuhq/novu) | Kommunikation och notifieringar över flera kanaler. MIT-kärna och kommersiella delar enligt repo. | Möjlig produktkomponent när flera kanaler, användarpreferenser och notifieringsflöden behövs. | Avvakta. För enkla kundmejl börjar vi med mallar och befintlig godkänd leverantör. Kontrollera licens per fil/paket. |
| [Formbricks](https://github.com/formbricks/formbricks) | Länk-, webb- och produktundersökningar. AGPLv3-kärna och separata Enterprise-delar enligt repo. | Möjligt separat verktyg för kundfeedback och efterfrågevalidering. | Inte förstahandsval för kodkopiering till Zeus produkter. Bedöm AGPL- och Enterprise-villkor utifrån faktisk användning före integration. |

## Samlad ordning, inklusive tidigare granskade referenser

1. Få ett godkänt projekt genom hela kedjan: bygge, tester/granskning, publicering, betalning och verifierad uppföljning. Nytt verktyg ska lösa ett konkret hinder i denna kedja.
2. Första SaaS-produkten: utvärdera utvalda delar av nextjs/saas-starter samt officiella Stripe-exempel mot befintlig kod; bygg inte en andra betalväg.
3. Leveranskvalitet: Playwright och Promptfoo för faktiska produkt- respektive modelltester. Skippade tester räknas inte som godkänd leverans.
4. TypeScript-ändringar: ts-morph och ast-grep är hämtade som versionslåsta referenser i PR #7. Ingen integration eller effektivitetsvinst är verifierad.
5. Kundkommunikation: React Email när produkten kräver det. Konton, mandat och leverantörsvillkor hanteras separat.
6. Försäljningsuppföljning: Umami när trafikmätning behövs; använd betalningskällan för verifierad intäkt. Mät resultat efter samtliga kostnader, inte bara besök eller genererade produkter.
7. Effektivare modellval: prova representativa uppdrag och jämför kostnad, tid och godkända resultat i Växeln innan ett nytt routingramverk införs.

## Beslutskriterium

Hämta eller inför en komponent när den har ett identifierat användningsfall i ett godkänt projekt, en accepterad licens, en avgränsad integrationsväg, rimlig driftbörda och ett mätbart acceptanskriterium. GitHub-popularitet är ett researchfilter, inte belagd kundefterfrågan eller ett bygggodkännande.
