# Kimi Claw: schema för bevisanspråk

Status: schema- och bindningskontroll, aldrig livebevis.

cloud/kimi_claw_evidence.py kontrollerar endast ett komplett, secret-fritt
anspråkspaket som binder samma task, hook-run, request-hash, commit och draft-PR.
Det skiljer uttryckligen hostad Kimi Claw via OpenClaw-hook från Kimi modell-API
och browserautomation.

Observersträngar och self_reported=false är vanliga, oautentiserade claims.
Även ett perfekt syntetiskt paket får därför bara resultatet
verification_level=schema_only och live_verified=false. Agentens egen rapport
räcker aldrig. Alla objekt har exakt schema; saknade och okända fält nekas.

Schemaanspråken omfattar terminalt completion-kvitto, dedikerad zeus-pilot,
401/403 med fel token, replay med samma run/request, GitHub-avstämning utan
dispatch efter gateway-restart, exakt en tillåten fil, omgergad draft-PR, dator
och webbläsare offline samt uppmätt faktisk SEK-kostnad. Inga tokens eller
andra hemligheter ingår.

Schemafunktionen gör inga nätanrop och autentiserar inte proveniensen. Ett
godkänt syntetiskt unit-test bevisar därför endast format och intern bindning.
En separat betrodd adapter måste autentisera oföränderliga kvitton från verklig
hostad Kimi Claw, GitHub API, hookobservatör, offlineintervall och
providerkostnad. Först den adaptern får skapa ett separat driftskvitto; detta
resultat får aldrig öppna livegrinden.
