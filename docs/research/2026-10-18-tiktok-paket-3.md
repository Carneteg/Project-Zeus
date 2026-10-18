# TikTok-research, paket 3: fördjupning (2026-10-18)

**Källa:** ChatGPT går igenom klippen i [registret](2026-10-18-tiktok-paket-2-register.md)
ett i taget och identifierar verktyget i videobilden när beskrivningen
saknar namn. Claude jämför sedan med Zeus. Paketet fylls på allteftersom.
Det bygger på [paket 1](2026-10-18-tiktok.md) och [paket 2](2026-10-18-tiktok-paket-2.md).

**Det här är research, inte ett mandat.**
- Inget är installerat och inga konton är skapade.
- Inga anrop är gjorda och inga nycklar finns.
- Kandidaterna nedan blir arbete först efter Tobias beslut.

## 1. TestSprite: oberoende acceptanstester (kandidat)

- **TikTok:** https://www.tiktok.com/@nategold.ai/video/7490994868202851606
  - Det är registrets post 29, som tidigare stod som "oklart".
  - ChatGPT såg namnet TestSprite i videobilden.
  - Videons löfte om "ZERO errors" är inte belagt.
- **Primärkällor (lästa av ChatGPT, inte av Claude):**
  - https://www.testsprite.com/solutions/mcp
  - https://www.testsprite.com/blog/how-the-testsprite-mcp-testing-loop-works

  Källorna beskriver en MCP-koppling som låter en kodagent planera,
  generera, köra och analysera tester mot en körande app.
- **Okänt:**
  - pris;
  - vilka behörigheter och nycklar som krävs;
  - var testerna körs (TestSprites moln eller lokalt);
  - vilken data som lämnar oss: kod, URL:er och skärmbilder.

### Zeus i dag

| Förmåga | Zeus | Var |
|---|---|---|
| Kontrakt, migrationer, självtester, växeln och klienttester i CI | Ja, fyra obligatoriska kontroller före merge till main | `.github/workflows/kontrakt.yml` |
| Röktest av projektsajten före publicering | Ja. Lokal server och Chromium, alla anrop utåt spärrade. | `rokprov.py` (ADR-002) |
| Visuell granskning på desktop och mobil | Ja. Deterministiska fel (stoppar publiceringen) och varningar. Skärmbilderna sparas som verifierat steg. | `visuell.py` |
| Oberoende granskning före leverans | Ja, via växeln inom uppdragets budget | 085 |
| Stegkontroller och verifiering före "klart" | Ja | 101, `verify_completion` |
| **Användarresor i flera steg** (fylla i, ladda upp, vänta på svar, godkänna) | **Nej.** Röktestet och den visuella granskningen laddar sidor men går inte igenom ett flöde. Kommandobryggans klienttester körs i Node, inte i webbläsare. | – |
| **Testfall skrivna av någon annan än byggaren** | **Delvis.** Granskaren läser koden och skärmbilderna men skriver och kör inga egna tester. | – |

**Luckan** är alltså inte tester i allmänhet. Den gäller två saker:
- **Resor genom ett flöde:** tester som går igenom flera steg, inte bara
  laddar sidor.
- **Oberoende testfall:** att någon annan än byggaren skriver testerna.
  Det skulle fånga fall där byggaren testar det den själv byggt och
  missar samma sak två gånger.

### Risker mot Zeus regler

- **Projektens innehåll:** om TestSprite läser kod eller sidor i en
  projektsajt hamnar innehåll hos tredje part. Ett prov får därför bara
  köras mot Zeus egen staging med testdata.
- **Nätet:** röktestet spärrar alla anrop utåt. En molntjänst behöver i
  stället nå en publik staging-adress, till exempel en förhandsvisning i
  Vercel, alltså en ny exponering.
- **Nycklar:** en TestSprite-nyckel ska bara ligga i `zeus_secrets` eller i
  en utvecklingssession, aldrig i en agents miljö i drift (ADR-001).
- **Dubbelt styrlager:** resultatet får bara bli underlag. Grindarna (CI,
  röktest, granskning) fattar fortfarande beslutet.

### Jämförelse först, sedan ett prov

1. **Jämför med vårt eget alternativ (0 kr).**
   - Vi skriver en Playwright-resa själva på samma motor som `rokprov.py`.
   - Resan: ladda upp en testfil → analys → godkännande → arkiv.
   - Den körs mot en förhandsvisning i Vercel med testdata.
   - Då får vi resetestet utan ny leverantör. Det enda vi saknar är
     testfall skrivna av någon annan än byggaren.
2. **Avgränsat TestSprite-prov, bara om Tobias beslutar det.**
   - Samma resa, samma staging och samma testdata.
   - Prisuppgifter och nödvändiga behörigheter är utredda först.
   - Ett tak i kronor.
   - Inga riktiga nycklar och inga projektsajter.
3. **Verifiera fynden.**
   - Varje fel TestSprite rapporterar reproduceras med ett eget test i
     repot innan det räknas som verkligt.
   - Vi räknar hur många fynd som är verkliga och hur många som är falska
     larm.
   - Sedan jämför vi mot vad punkt 1 fångade.

| Arbete | Teknisk svårighet | Kostnad | Beslut |
|---|---|---|---|
| Medel | Medel: staging, testdata och en MCP-koppling | Okänd. Pris och behörigheter är inte utredda. | **Kandidat.** Jämför med punkt 1 först. Inget mandat att installera eller köpa. |

## 2. Övriga identifierade verktyg

| Verktyg | Vad det är | Bedömning |
|---|---|---|
| Rocket | Appbyggare som exporterar Flutter, alltså ett alternativ för mobilappar | Hör till spår E i paket 2. **Ingen åtgärd** förrän ett godkänt projekt kräver en native-app. Då jämförs Rocket med Natively och Rork. |
| Emergent | Appbyggare (post 32 i registret) | **Överlapp** med Zeus byggväg. Ingen åtgärd. |
| TopoExport | Kartor och terrängassets | Hör till spår H i paket 2. **Bara vid projektbehov**, och licensen kontrolleras först. |
| Ardor.cloud | Plattform för att bygga agenter | **Överlapp.** Den skulle ge ett andra styrlager vid sidan av Zeus exekverare (ADR-001). Ingen åtgärd. |

ChatGPT fortsätter avdubbla de övriga klippen, och nya fynd läggs till här.
