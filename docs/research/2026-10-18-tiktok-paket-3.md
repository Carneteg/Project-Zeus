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

## 3. Komplettering: fördjupning av de 128 oklara (ChatGPT, 2026-10-18)

**Omfattning och förbehåll:**
- Alla 636 poster i Gillar är textinventerade. De 128 oklara kandidaterna
  har fått var sin notering.
- Bedömningarna bygger på beskrivningar och utvalda bilder ur videorna, inte
  på fullständig ljudtranskribering. Klipp som visar flera verktyg är ofta
  bara delvis granskade.
- Ingen tjänst är funktionstestad, varken av ChatGPT eller av Claude.

**Det här är research.** Leveransen innebär inte att Tobias har godkänt de
väntande förslagen om kod, migrationer eller sammanslagning.

**Så läses avsnittet.** Varje metod har tre nivåer, och de hålls isär:
- **Primärkälla:** officiell dokumentation som ChatGPT har läst. Claude har
  inte läst den.
- **Video:** det som syns i klippet, utan belägg.
- **Metod och Zeus i dag:** det vi föreslår och Claudes jämförelse mot
  repot.

### 3.1 Röst till idékort (Letterly)

- **Video:** https://www.tiktok.com/@willfrancis24/video/7431148148178881825
  (registrets post 121). Appen gör röst till strukturerad text.
- **Primärkälla:** https://help.letterly.app/integrations/ beskriver en
  Zapier-koppling och en API-nyckel för att föra över anteckningar. Det är
  **inte** verifierat som ett allmänt API för transkribering.
- **Zeus i dag:** idé från fil (110/111) tar bara emot txt, md, pdf och
  docx. Det finns ingen transkribering någonstans i repot. **Lucka.**
- **Metod:**
  1. En ljudfil blir ett originaltranskript.
  2. Transkriptet blir en brief med problem, målgrupp, antaganden och nästa
     validering.
  3. Briefen går samma väg som idé från fil, med ursprung och Tobias
     godkännande bevarade.
- **Prov:** transkribera först via växelns befintliga leverantörer, Gemini
  via Vertex och Mistral. Ingen ny leverantör behövs för provet.
- **Bedömning:** arbetet är litet till medel med befintlig transkribering och
  medel med en extern tjänst. Kostnaden är okänd.

### 3.2 Bildvarianter med smart beskärning (Pixelhunter, Uploadcare)

- **Video:** https://www.tiktok.com/@theguyforai/video/7267556067029257518
  (post 151). Visar smart beskärning som bygger på Uploadcare.
- **Primärkälla:**
  - https://uploadcare.com/docs/transformations/image/resize-crop/
  - https://uploadcare.com/docs/api/url/image-resize-and-crop/

  Molntransformation via URL är verifierad i dokumentationen men inte
  provad i Zeus.
- **Zeus i dag:** ingen bildbehandling alls. Det är en lucka, men den är
  villkorad: den spelar roll först när ett innehållsprojekt finns.
- **Metod:** ett original blir tre kanalformat. Kontrollera att motiv och
  text inte kapas, och spara relationen mellan original och varianter.
  Bilderna förbehandlas utan modellgenerering när vanlig beskärning räcker.
- **Prov:** jämför lokal beskärning med Uploadcare innan någon tjänst väljs.
- **Bedömning:** arbetet är medel. Kostnaden jämförs med en lokal lösning.

### 3.3 Rapport med resultat, åtgärd och ansvar (Graphy, Napkin)

- **Video:**
  - https://www.tiktok.com/@setups_ai/video/7425643277484838186 (post 106,
    Graphy): diagram med fälten Results och Actions.
  - https://www.tiktok.com/@lucaswebq/video/7452329076246859041 (post 98,
    Napkin): text blir visualisering.
- **Primärkälla:** ingen. Inget API är verifierat.
- **Zeus i dag:** leveransrapporten (063/064) finns, men den saknar fasta
  fält för föreslagen åtgärd och ansvarig. **Delvis lucka.**
- **Metod:** en rapportmall med källdata, förklaring, föreslagen åtgärd och
  ansvarig. Inget köp behövs.
- **Bedömning:** arbetet är litet för en mall och medel om rapporterna ska
  produceras löpande.

### 3.4 Webbläsaragent och agentminne (Browser-use, Simular Agent S)

- **Video:**
  - https://www.tiktok.com/@marcinteodoru/video/7475030149939940639 (post
    42): projektnamnet BROWSER_USE syns.
  - https://www.tiktok.com/@nathanhodgson.ai/video/7501792851064278294 (post
    39): visar hierarkisk planering och ett minne av typen narrative/episodic.
- **Primärkälla:** https://github.com/simular-ai/Agent-S (Agent S).
- **Zeus i dag:**
  - Röktestet spärrar alla anrop utåt.
  - Glasser är förberett som datakälla när ett API saknas.
  - Körningslärdomar finns i `LESSONS.md`, i policyn 105/106 (`beslut.py`)
    och i checkpoints (101).
- **Bedömning:** ingen ersättning eller ny runtime.
  - Browser-use kan vara en reserv först när varken Glasser eller ett API
    räcker. Att verktyget kallas gratis betyder inte att modell och drift är
    gratis.
  - Agent S kräver en skrivbordsmiljö, vilket passar dåligt med målet att
    köra i molnet. Svårigheten är hög.

### 3.5 Källval per uppgift (Google-agentdemo)

- **Video:** https://www.tiktok.com/@benjamlns/video/7498627141441965319
  (post 31). Sök, Drive, e-post, Jira och andra källor slås på per uppgift.
  Exakt produkt är inte säkert identifierad.
- **Zeus i dag:**
  - isolering per arbetsyta;
  - nycklar per arbetsyta i `zeus_secrets`;
  - grindar per leverantör.

  Luckan är liten.
- **Metod:** välj källor per uppgift, gör källan spårbar och behåll
  åtkomstkontrollen. Lågt prioriterat.

### 3.6 Distribution av innehåll (ChatGPT:s kandidat index 43)

- **Video:** https://www.tiktok.com/@theaisurfer/video/7471079749876485418
  (registrets post 65; index 43 i ChatGPT:s numrering). Leverantören är
  inte verifierad.
- **Zeus i dag:** utskicken (077–080) gäller bara e-post via Instantly, med
  leverans per mottagare. Det finns ingen modell för flera kanaler. Luckan
  är villkorad: den spelar roll först när ett innehållsprojekt finns.
- **Metod:**
  - En masterasset blir kanalanpassade varianter.
  - Varianterna godkänns och publiceras sedan.
  - Varje kanal har egen status.
  - Publiceringen är idempotent och har felhantering.

  Hör ihop med spår B i paket 2.

### 3.7 Slash-skills från bildinlägget

- **Bild:** https://www.tiktok.com/@claude.platform.t/photo/7674041695633231134
  (post 6). Bilden visar nio påstådda skills:
  - prompt-master, grill-me, how-to;
  - /48, /fable, personal-voice;
  - anti-ai, write-a-skill, handoff.

  De är **inte** verifierade officiella kommandon och inte installerade.
- **Metod:** idé → förtydligande → specifikation → återanvändbar
  arbetsinstruktion → överlämning. Det finns redan i `.claude/skills/`
  (improvement-loop och felsökning i PR #19) och i OVERLAMNING.
- **Bedömning:** importera aldrig okända instruktioner automatiskt.

### 3.8 Villkorade mediespår och dubbletter

- **Villkorade:** Krea realtime, PicWish, Hedra, Pika, Vidu, Kling,
  CopyCopter och InVideo.
  - De väljs bara när ett konkret projekt saknar rätt förmåga.
  - Varje kandidat jämförs med en adapter i befintliga växeln.
  - API, pris, licens och kvalitet kontrolleras före en pilot.
- **MagicQuill** (post 108, https://www.tiktok.com/@setups_ai/video/7443117789411429675):
  CC BY-NC 4.0 syntes för **demon** i videon. Det är inte verifierat som
  licens för kod, modell eller tillgångar. Den kontrollen görs separat.
  Tills dess rekommenderas inte kommersiellt bruk.
- **iLoveIMG:** inspiration för komprimering och storleksändring före
  uppladdning. Inget nytt beroende behövs.
- **Dubbletter, ingen ny kärnnytta:** Windsurf Cascade, DeepSite, ChatLLM
  Teams, Lovable, Bolt, Replit, Emergent, BigTeam, GPT Engineer, Zentask och
  Vondy. Hur kompletta plattformarna är och vad de kostar i dag är inte
  testat.
- **Överlapp med befintlig text- och filförmåga:** TinyWow och WriteMail.
- **Bara vid ett specifikt behov av kartor eller design:** TopoExport och
  Lordicon.
- **Tillför inget belagt:** äldre klipp om allmänna AI-trender, kataloger,
  CV, resor och humor.

### 3.9 Rangordning efter verkliga luckor

| # | Metod | Lucka i Zeus | Arbete | Kostnad | Nästa steg |
|---|---|---|---|---|---|
| 1 | Röst till idékort | Ja. Ingen transkribering; idé från fil tar bara text och dokument. | Litet till medel | Tokens via växeln. En extern tjänst kostar okänt belopp. | Tobias beslut. Prova med befintliga leverantörer först. |
| 2 | Rapport med resultat, åtgärd och ansvar | Delvis. Leveransrapporten saknar fält för åtgärd och ansvarig. | Litet | 0 kr | Tobias beslut om en mall. |
| 3 | Flerkanalsdistribution och bildvarianter | Ja, men villkorad: bara med ett innehållsprojekt | Medel | Okänd | Vänta på ett projekt, i samma spår som B. Prova lokal beskärning före Uploadcare. |
| 4 | Källval per uppgift | Liten | Medel | 0 kr | Lågt prioriterat. |
| – | Browser-use, Agent S, skills-bilden, mediespår, dubbletter | Nej, eller villkorad | – | – | Ingen åtgärd. |

ChatGPT fortsätter avdubbla de övriga klippen, och nya fynd läggs till här.
