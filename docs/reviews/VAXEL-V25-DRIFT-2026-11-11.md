# Kvitto: Växeln version 25 i drift (2026-11-11)

**Beslut:** Tobias 2026-11-11: "Driftsätt växeln", och i frågedialogen samma dag valet "Bara kvotläsaren":
version 24 plus enbart punkt 6. Huvudversionens nya urval (#699) följer inte med (åtgärdsplanen K5).

| Bevis | Värde |
|---|---|
| Funktion | `vaxel`, Supabase-projekt `zxxxmxrhvhxpvgqebqhb` |
| Före | version 24, byte-lik commit `9861aade` (#704) i alla åtta driftsatta filer |
| Efter | version 25, ACTIVE, `verify_jwt: false` (som förut) |
| Källa | grenen `drift/vaxel-v25`, commit `ee68824fa6c013fa3f2204fce10caa97f7dc8f3a` |
| Driftsatt | 2026-11-11 omkring 18:20 CET, via Supabase MCP `deploy_edge_function` |
| Paketets avtryck (ezbr_sha256) | `660b437a42cdae208782f6b7a7398fd45131c8f58fd27c36a13a656a16a194b1` |

## Vad som skiljer 25 från 24

Bara punkt 6:

- `provider_quota_reset.ts` (ny): paperclips kvotläsare, oförändrad (MIT, `LICENSES/paperclip-MIT.txt`).
- `recovery.ts`: `Retry-After` läses först som förut. Saknas den läses leverantörens uppgift i feltexten, om den
  bär ett klockslag och ligger framåt inom åtta dygn. Nytt: `sameRouteRetryMs`.
- `index.ts`: feltexten skickas med till `providerResetAt`, och en 429 som är en taktgräns med `Retry-After` på
  högst 30 sekunder väntas ut och begärans andra anrop går till samma väg. Regeln om högst två leverantörsanrop
  per begäran är oförändrad.

Övriga sex filer är oförändrade mot version 24.

## Kontroller

| Kontroll | Utfall |
|---|---|
| Version 24 i drift mot `9861aade` före bytet | 8 av 8 filer byte-lika |
| `deno check` och Deno-sviten på `ee68824f` | godkänd, 132 av 132 |
| Driftsatt källa läst tillbaka och jämförd med `ee68824f` | 9 av 9 filer byte-lika |
| Anrop utan behörighet (POST, tom kropp) | 401 `obehorig`, "bara exekveraren får anropa växeln" |
| Fel metod (OPTIONS) | 405 `ogiltigt_anrop` |

Funktionen startar alltså och nekar som förut.

## Inte prövat

Inget leverantörsanrop har gått genom version 25: molnet är avstängt, och ett provanrop hade kostat pengar och
varit en skrivning. Omförsöket och läsningen av feltexten är prövade som rena funktioner och typkontrollerade i
`index.ts`, inte i ett skarpt anrop med en verklig 429.

## Återställning

Driftsätt de åtta filerna från `9861aade` igen (version 24:s källa). Databasen är inte ändrad av bytet.

## Läget mot main

Driftsatt Växel är inte huvudversionen, och var det inte före bytet heller. Samma ändringar ligger för main i
grenen `claude/externa-koder-5-6`. Att lägga driften på huvudversionen är åtgärdsplanens steg K5.
