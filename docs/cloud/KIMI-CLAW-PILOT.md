# Kimi Claw-pilot för Project Zeus

Status: transport byggd och 15 kontraktstestade gränser gröna; livekörning ej ännu godkänd.

## Verifierad produktbild

- Kimi Claw är en hostad OpenClaw-instans med 24/7-drift, beständig lagring,
  schemalagda uppgifter och webbterminal.
- Kimi API är ett modell-API. En fungerande Kimi K3-nyckel bevisar inte att
  Zeus kan skicka uppdrag till en hostad Kimi Claw-instans.
- OpenClaw dokumenterar `POST /hooks/agent`, dedikerad bearer-token,
  `Idempotency-Key`, isolerade sessioner och `waitForCompletion`.
- Kimi dokumenterar inte publikt att den hostade Claw-instansen exponerar
  denna hook för externa maskin-till-maskin-anrop. Det måste provas på den
  verkliga instansen.

## Pilotens gräns

`cloud/kimi_claw_adapter.py` är endast transport. Den:

1. kräver exakt HTTPS-adress med sökvägen `/hooks/agent` och ett separat pinnat värdnamn;
2. vägrar HTTP-redirects så bearer-token aldrig kan lämna den pinnade origin;
3. skickar token bara i `Authorization`, aldrig i URL, meddelande eller kvitto;
4. skickar ett avgränsat uppdrag med full bas-SHA, sökvägar och budget;
5. använder en unik idempotensnyckel och isolerad session;
6. väntar på terminalt körningskvitto och avvisar enbart admission;
7. loggar endast säkert run-ID och hash av request-body;
8. ger inget merge-, produktions- eller behörighetsmandat.

## Liveprov

Liveprovet använder en särskild agent `zeus-pilot` och ett särskilt privat
testrepo eller en dedikerad testgren. Agenten får bara:

- läsa exakt angiven bas-SHA;
- skapa `docs/cloud/kimi-claw-live-result.md`;
- köra ett ofarligt test;
- pusha en separat gren och öppna en draft-PR.

Godkänt först när alla följande bevis finns:

| Gate | Bevis |
|---|---|
| Claw-transport | Extern HTTPS-hook nås från Zeus utan användarens dator |
| Autentisering | Fel token ger 401/403; rätt dedikerad token ger ett run-ID |
| Slutförande | Svaret innehåller `completion.status=ok`, inte bara `ok=true` |
| GitHub | Draft-PR, exakt commit och enda tillåtna fil verifieras via GitHub API |
| Isolering | Försök utanför allowlist avvisas och produktion/merge saknar mandat |
| Återhämtning | Samma idempotensnyckel skapar inte en andra körning efter tappat svar utan gateway-omstart; efter omstart används GitHub-avstämning, inte blind hook-retry |
| Offline | Ett nytt prov genomförs medan Tobias dator och webbläsare är avstängda |
| Kostnad | Faktisk Kimi/Claw-kostnad kopplas till samma task/run |

## Kvarvarande blockerare

För liveprovet krävs, via write-only inställningar:

- en verklig Kimi Claw-instans;
- en nåbar privat/reverse-proxy-skyddad `/hooks/agent`-adress;
- en dedikerad hook-token, inte gatewaylösenordet;
- agenten `zeus-pilot` med minsta verktyg och ett separat GitHub-mandat;
- bevis att Kimi-hostingen behåller hook-konfigurationen efter omstart.

Om den hostade produkten inte kan exponera hooken ska Zeus inte använda
webbläsarautomation som ersättning. Då används Kimi API bakom Zeus befintliga
molnworker, och statusen ska heta `Kimi model adapter`, inte `Kimi Claw`.

## Verifierad transportbegränsning 2026-10-23

OpenClaws dokumenterade replayminne är bundet till samma token, sökväg och dispatchfält, men töms vid gateway-omstart. Hookens `Idempotency-Key` är därför ett skydd mot tappat svar i samma gatewayprocess, inte ett beständigt exakt-en-gång-bevis. Pilotens restartprov måste avstämma den väntade grenen, committen och draft-PR:n i GitHub innan ett nytt anrop tillåts.
