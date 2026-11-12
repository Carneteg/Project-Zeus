# Kvitto: Växeln version 26 i drift (2026-11-12)

**Beslut:** Tobias 2026-11-12 sa "ja på allt" till förslaget om kontrollprovet:
- rätta provet;
- lägga rättelsen på `drift/vaxel-v25`;
- publicera v26;
- stämma av och prova om.

Huvudversionens målval (K5) följer inte med, precis som för v25.

| Bevis | Värde |
|---|---|
| Funktion | `vaxel`, Supabase-projekt `zxxxmxrhvhxpvgqebqhb` |
| Före | version 25, byte-lik `drift/vaxel-v25` @ `ee68824f` i alla 9 filer (läst 12:31 CET före bytet) |
| Efter | version 26, ACTIVE, `verify_jwt: false` (som förut) |
| Källa | `claude/vaxel-v26-kontrollprov` @ `8365c273`, mergad till `drift/vaxel-v25` som `61cd0c19` (#759) |
| Driftsatt | 2026-11-12 omkring 12:46 CET, via Supabase MCP `deploy_edge_function` |
| Paketets avtryck (ezbr_sha256) | `922a45019eef00c016539c3fce62e6026d3f1f602be6872678184f49d73e23e8` |
| Samma rättelse i main | #760 (`d5ba06b4`) |

## Varför

Startvägens kontrollprov 2026-11-12 01:48 CET fick HTTP 400 för båda modellerna:
- Opus 5.5 svarade `tool_choice_invalid`;
- Kimi K3 svarade `invalid_request`.

Proven bokfördes som fel för 0 kr men avslutades aldrig. Leasen gick ut, och båda anslutningarna fastnade i "Utgånget kontrollprov måste stämmas av". Sonnet 5.5 delar Anthropic-nyckeln med Opus och väntade därför också.

## Vad som skiljer 26 från 25

- **`recovery.ts`, verktygsval:** `tool_choice` är `{type: "auto", disable_parallel_tool_use: true}` i stället för `{type: "tool"}`. Tvingat verktyg avvisas av Opus 5.5, Sonnet 5.5 och Fable 5.1/5.2, och Kimi nekar det översatta function-valet.
- **`recovery.ts`, tankeblock:** tankeblock (`thinking`, `redacted_thinking`) räknas inte när svaret prövas. Exakt ett svar krävs som förut.
- **`index.ts`, avslut:** varje leverantörsfel på ett kontrollprov avslutar provet som underkänt (`zeus_modellanslutning_slutfor`), även ett oklassat 400, och ingen annan väg prövas. Osäkra utfall (5xx, transportfel, svar med usage) ligger kvar låsta som förut.

Övriga sju filer är oförändrade mot version 25.

## Kontroller

| Kontroll | Utfall |
|---|---|
| CI på `8365c273` | 6 av 6 gröna, inklusive Deno-sviten och migrationer med självtester |
| `tests/vaxel-recovery.test.mjs` med accounting | 135 av 135; motprov: de 3 nya proven faller mot den gamla koden |
| Codex på `8365c273` | inga fynd |
| Driftsatt källa läst tillbaka och jämförd med `8365c273` | 7 av 9 filer byte-lika; `index.ts` och `core.ts` skiljer bara i tomma rader i filslutet (3 respektive 1), som inte kom med i publiceringen; koden i övrigt är identisk |
| Anrop utan behörighet (POST, tom kropp) | 401 `obehorig`, "bara exekveraren får anropa växeln" |
| Fel metod (OPTIONS) | 405 `ogiltigt_anrop` |

## Inte prövat än

Inget kontrollprov har ännu gått genom version 26. Opus och Kimi stäms av och provas om när Tobias trycker på "Stäm av och pröva nu" i Modellanslutningar (#763, mergad som `9f3fdef4`). Sonnet provas därefter av sig själv. Utfallet läses av separat.

## Återställning

Driftsätt de nio filerna från `ee68824f` igen (version 25:s källa). Databasen är inte ändrad av bytet.
