# Rollpaket

Rollpaket (skills) för rollerna i [ROLLKARTA.md](../ROLLKARTA.md). Ett paket är en instruktion med arbetssätt, checklista och lärdomar. `_gemensamt.md` gäller alla roller.

**Status 2026-12-05:** utkast. Paketen har bara provats i en torrkörning med Claude-modeller på Elpriskollens data, med läsning och utan någon åtgärd utåt. De används inte i Zeus körning ännu. Enligt ROLLKARTA ska ett paket klara rollens prov på frysta exempel och följa med anropet som styrkontrakt med version och sha256 innan det används skarpt.

Rollprov 1 (2026-12-05):

| Roll | Paket | Modell | Utfall mot facit | Chefens utlåtande |
| --- | --- | --- | --- | --- |
| PM | v0.1 | claude-haiku | 5 av 5. Första försöket levererade inget svar | – |
| Marknadsförare | v0.1, sedan v0.2 | claude-haiku | 4 av 5, sedan 5 av 5 | ÄNDRA (teckenräkning, kanal) |
| Säljare | v0.1 | claude-haiku | 5 av 5. Första försöket levererade inget svar | ÄNDRA (beslutsformat, regelcitat) |
| Supportagent | v0.1, sedan v0.2 | claude-haiku | 3,5 av 4, sedan 4 av 4 | ÄNDRA alla fyra (löften utan kanal, frågade efter belopp) |
| Projekt-vd | v0.1 | claude-opus | 4 av 4. Ett felaktigt tekniskt påstående om utm, som kom från underlaget | – |

Lärdomarna står sist i respektive paket.

## Gemensam arbetsprincip vid nya behov

Pröva i tur och ordning befintlig Zeus-funktion, godkänt delbart resultat från annat projekt, [kompetensbiblioteket](../KOMPETENSBIBLIOTEK.md), etablerad öppen lösning, godkänd tjänst, anpassning och sist egenutveckling. Stanna vid första tillräckligt bra och tillåtna alternativ. Begär saknat underlag genom ordinarie väg. Detta ger ingen rätt att läsa andra projekt, söka externt eller installera något.

För en liten rättning räcker en rad om vad som återanvänds. För en betydande ändring anger beställaren alternativ och källa, funktionell passform, dokumentation, kvalitet, senaste underhåll, licens, säkerhet, integritet och beroenden. Jämför integration, drift, byte och avveckling över samma tid med egenutveckling. Notera leverantörslåsning, ersättare, osäkerhet och verifierbart utfall. Motivera egen lösning särskilt för styrning, affärsregler och konkurrensfördelar. Behåll version, ägargrindar och oberoende granskning.
