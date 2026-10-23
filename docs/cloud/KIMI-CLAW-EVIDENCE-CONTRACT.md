# Kimi Claw: maskinläsbart livebevis

Status: verifieringskontrakt, inte livebevis.

`cloud/kimi_claw_evidence.py` godkänner endast ett komplett, secret-fritt
bevispaket som binder samma task, hook-run, request-hash, commit och draft-PR.
Det skiljer uttryckligen hostad Kimi Claw via OpenClaw-hook från Kimi modell-API
och browserautomation.

Paketet måste byggas av betrodda observatörer: hookdata från Zeus transportsida,
PR-data från autentiserat GitHub API och offlineuppgift från en separat
Zeus-molnobservatör. Agentens egen rapport räcker aldrig. Alla objekt har exakt
schema; saknade och okända fält nekas.

Grindarna kräver terminalt completion-kvitto, dedikerad `zeus-pilot`, 401/403
med fel token, replay med samma run/request, GitHub-avstämning utan dispatch
efter gateway-restart, exakt en tillåten fil, omgergad draft-PR, dator och
webbläsare offline samt uppmätt faktisk SEK-kostnad. Inga tokens eller andra
hemligheter ingår.

Validatorn gör inga nätanrop och autentiserar inte själv proveniensen. Ett
godkänt syntetiskt unit-test bevisar därför endast kontraktet. Livegrinden är
fortsatt stängd tills verkliga observatörer levererar paketet från rätt miljö.
