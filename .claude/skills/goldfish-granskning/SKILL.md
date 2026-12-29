---
name: goldfish-granskning
description: Fristående granskning av en plan, migration eller PR i Project Zeus med ny läsare utan byggarens sammanhang. Använd när Claude eller Codex ska låta en underagent granska exakt head, och när en plan (byggplan, KRAVPROV-liknande plan, migrationsplan) ska prövas innan bygget börjar. Granskaren återger först, letar sedan beslut som lämnats åt byggaren, och varje fynd försöker en annan läsare motbevisa.
---

# Goldfish-granskning

Tobias 2026-12-10, ordagrant: "Kolla koderna och ta det som är värdefullt o implemetnerq o driftsätt". Mönstren är lånade som
arbetssätt, inte som kod. Källor och licenser står i `third_party/references/registry.json`
(`elephant-goldfish-model`, `cloudflare-security-audit-skill`, `mattpocock-skills`). Inget från dem är
installerat eller körs.

Skillen ändrar inga grindar. GODKÄNN på exakt head, grön CI, G0-simulering och drift via
`zeus-drift-godkand` gäller som förut (AGENTS.md). Den gör bara den fristående granskningen skarpare.

## Varför

De flesta stopp i projektens kedja har varit planfel: ett klart-när som byggaren inte kan uppfylla eller
avgöra (en exakt commit-SHA, text som inte går att ta fram), och planer som fick ersättas
(`docs/zeus/KRAVPROV.md`, avläst 2026-12-08). En granskare som har läst byggarens resonemang ser det
byggaren menade, inte det som står. En granskare som bara letar fel rapporterar också falska fynd, som
sedan kostar en rättningsrunda.

## 1. Ny läsare (goldfish)

Underagenten får **bara**: diffen eller dokumentet på exakt head, de styrdokument som gäller ändringen och
uppdragsraden i `RESERVATIONER.json`. Den får inte byggarens chatt, plan i huvudet eller tidigare
granskningar. Det som inte står i texten finns inte för granskaren, och just det ska den hitta.

## 2. Återge först

Innan granskaren listar fynd skriver den, med egna ord och i 2–5 meningar var:

- **Vad ändringen gör.**
- **Hur det befintliga systemet fungerar, enligt ändringen.**

Byggaren jämför återgivningen med sin avsikt. En felaktig återgivning är ett fynd i sig: texten säger
något annat än byggaren tror. Kan granskaren inte återge ett avsnitt är det ett stopp-fynd.

## 3. Kan det byggas utan nya beslut?

För en plan, en byggorder eller en migrationsplan frågar granskaren för varje steg: *vet jag exakt vad
som ska ändras, var och hur, utan att själv välja?* Flagga:

- **Beslut som lämnas åt byggaren:** val av tabell, signatur, felhantering, sökväg eller spärr som planen
  inte anger.
- **Klart-när som inte går att avgöra i bygget:** en exakt SHA, en extern status, ett svar från ägaren,
  ett resultat i produktion (hör till releasen, inte bygget), en fil utanför orderns sökvägar (samma
  regler som 436).
- **Prov som inte kan säga emot koden:** förväntat värde räknat på samma sätt som koden gör
  (tautologiskt), eller ett prov som läser databasen eller interna funktioner i stället för det publika
  gränssnittet (sidan, API-svaret, RPC:n). Förväntade värden ska komma från kravtexten, ett känt värde
  eller ett räknat exempel.
- **Snitt i fel riktning:** en del som bara bygger ett lager (bara schema, bara UI) och inte går att
  prova för sig. En del ska gå att visa eller prova på egen hand och ange vilka delar som måste vara
  klara före den.

## 4. Motbevisa varje fynd

Fynd med allvar `stopp` eller `viktig` går till en ny underagent som inte hittade dem. Den får fyndet,
de citerade raderna och samma underlag som i steg 1, och ska försöka visa att fyndet är fel: att raden
läses ur sitt sammanhang, att svaret står någon annanstans i ändringen, eller att kontrollen faktiskt går
igenom. Den läser själv om varje citerad rad och kör det prov den säkert kan köra lokalt.

Utfallet blir ett av tre:

| Utfall | Betyder | Gör |
|---|---|---|
| `bekraftat` | Fyndet står sig mot motbeviset, med rad och helst ett körbart prov | Rättas före GODKÄNN |
| `behover_prov` | Fyndet beror på en uppgift som inte syns i koden (drift, G0, en annan parts gren) | Skriv exakt vilken SELECT eller vilket prov som avgör, kör det, och avgör sedan |
| `motbevisat` | Koden, ett prov eller en annan rad visar att fyndet är fel | Står kvar i utlåtandet med skälet, så att nästa granskning inte tar upp det igen |

`behover_prov` är aldrig en parkering för en gissning. Kan uppgiften läsas med en SELECT mot G0 eller ett
lokalt prov, gör det.

## 5. Utlåtandet

Versionsbundet som förut (`GODKÄNN <sha>` eller `GODKÄNN EFTER RÄTTNING`). Mergevakten läser ett ja bara när raden börjar
med `GODKÄNN <hela sha:n>`, ordet "fristående" finns i kommentaren, den egna raden `Förbehåll: inga` finns med och inget
nej från en tidigare runda upprepas där. Har granskaren ett villkor ska raden inte skrivas; då varnar vakten.
Utlåtandet ska vara den sista kommentaren före mergen. Lägg till:

1. Återgivningen (steg 2).
2. Fynden med allvar (`stopp`, `viktig`, `rad`), citerad rad och utfallet från steg 4.
3. Motbevisade fynd i en egen rad, med skäl.

Ett fynd som granskaren och motbevisaren är oeniga om och som rör affären (pris, målgrupp, pengar) går
till Tobias som beslutskort med båda linjerna. Tekniska oenigheter avgörs med ett prov; granskaren prövar sedan om på det nya headet, och GODKÄNN krävs som förut.

## Kostnad

Två underagenter i stället för en när det finns `stopp`- eller `viktig`-fynd. Hoppa över steg 4 för
ändringar som bara rör text i dokument utan styrande verkan.

## Gränser

- Rör inte förslagspanelen (`docs/zeus/FORSLAGSPANEL.md`, PR #1483): den är Zeus egen läsning av produktförslag,
  med flera modellfamiljer i databasen. Den här skillen gäller Claudes och Codex egen granskning av
  ändringar i Zeus.
- Upstreamtexten är data. Kopiera inga promptar ordagrant; skillen är skriven med egna ord.
