# Säkerhet

Gå igenom varje release och knyt fynden till Git-revision och miljö.

- [ ] Pröva avgränsning mot andra projekt, skyddade sökvägar och hemligheter. Kontrollera separat granskning och schemaavvikelser.
- [ ] Kontrollera CSP med frame-ancestors, nosniff, Referrer-Policy och Permissions-Policy på alla fyra sidor.
- [ ] Kontrollera registrerade mottagare, ägda betalvägar och publika HTTPS-länkar. Använd GET utan kakor eller omdirigering. Skicka aldrig formulär i grinden.
- [ ] Stoppa publicering, utskick och debitering i skuggläge. Kontrollera att prov inte får Stripe eller salja.
- [ ] Kontrollera platsprecision enligt S11 före positionsanvändning. Stoppa om godkänd precision eller DPIA saknas.
- [ ] Spara bara tekniska kvitton. Prova saknad sida och faktiskt innehåll även när projektet är pausat.
