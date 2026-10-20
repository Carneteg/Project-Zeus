# AI Lokalnyheter: tekniskt prov av pi-durable-news-agent

**Underlag, inte beslut.** Tobias lämnade över provet via ChatGPT den 20 oktober 2026, och Claude har tagit emot det.

Överlämningen beställer dokumentation. Den beställer inte integration, installation, produktionsändring eller betalda modellanrop. Inget här ändrar Zeus kod, databas eller flaggor, och underlaget hålls åtskilt från testkontraktet (#107).

## Källa och version

| Uppgift | Värde |
|---|---|
| Repo | https://github.com/disler/pi-durable-news-agent |
| Granskad commit | `273b79bb8d3d8907cae9fbd6abd3da163ee2a343`. Det är inte verifierat att den är dagens main, och den flytande main ska inte användas. |
| ZIP (uppladdad av Tobias) | SHA-256 `b7497824b0bad1cc662b96515c6757997143493ae5167464125cb3ae0afeb0ab`, arkivkommentaren anger samma commit |
| Licens | MIT, Copyright (c) 2026 IndyDevDan. Attributionen ska bevaras, och beroendelicenserna ska kontrolleras före återanvändning. |

## Vad Claude har hämtat och verifierat (20 oktober 2026)

- **Koden vid exakt commit:**
  - Hämtad med `git fetch --depth 1 <repo> 273b79b…` till en separat referenskatalog utanför Zeus.
  - `git rev-parse HEAD` gav `273b79bb8d3d8907cae9fbd6abd3da163ee2a343`.
- **Den uppladdade ZIP-filen:**
  - SHA-256 stämmer med värdet ovan.
  - `diff -rq` mot git-trädet visar att den är identisk.
- **GitHubs arkiv-URL** (`/archive/<commit>.zip`): proxyn i miljön svarade 403. Den hämtades därför inte. Git-hämtningen och ZIP-jämförelsen ersätter den.
- **Källsidorna** hämtades med `curl -fsSL --max-time 25`: kommunens nyheter, evenemang, församlingens aktuellt och författarbesöket.
  - `municipal-state.json` togs fram med ChatGPTs metod (`json.loads`, ingen eval). Den gav 382 artiklar, varav 5 daterade 13 oktober eller senare. Det är samma tal som i ChatGPTs prov.
  - Snapshots och kontrollsummor finns bara i Claudes tillfälliga referenskatalog och är inte incheckade.
- **Stickprov i källkoden.** Alla fyra påståendena i underlaget stämmer:
  - `apps/dna-server-api/src/news/sources/webpage.ts` rad 8 och 20 kräver att länkar ligger under listsidans sökväg plus `/`.
  - `apps/dna-server-api/src/news/sweep-task.ts` rad 64 tar bort allt utom `a-z0-9.` före `similarity`, alltså även åäö.
  - Ingen modul under `apps/dna-server-api/src/news` har något fält för evenemangsstart.
  - `apps/dna-server-api/src/news/http.ts` rad 61 har `redirect: "follow"`. Ingen kontroll av interna adresser syns i filen.
- **Provskriptet** `pilot-local.ts` är sparat i referensprojektets rot. Den enda ändringen är `dir`, som pekar på Claudes evidence-katalog.

**Inte gjort av Claude:**
- `npm ci`, `node --import tsx pilot-local.ts`, `npm run check` och testsviterna. Här finns Node 22.22, och provet kräver Node 24 och en installation av 261 paket. Det är inte beställt.
- Ingen Jev, LLM, Firecrawl, TTS eller Spotify har körts.

## ChatGPTs utfall (Tobias överlämning, återgivet oförändrat i sak)

### Bygg och tester (Node 24.19.0)

- `npm ci --ignore-scripts` installerade 261 paket, och `npm run check` gav exit 0 i alla workspaces.
- `node --import tsx --test apps/dna-server-api/tests/*.test.ts`: 106 upptäckta tester, 105 godkända, 1 överhoppat liveprov och 0 fel.
- De utvalda delade sviterna (Jev client, command och policy, durable-agent, dna-sdk) gav 55 godkända och 0 fel. Jevs separata liveprov ingick inte.
- **SIGKILL mitt i grindtestet:**
  - Agenten startade om från checkpoint, utan dubbla bedömningar eller kort, med simulerade leverantörer.
  - Det bevisar inte exakt en debitering hos en verklig leverantör.
- **`npm test` via tsx CLI** stoppades av Unix IPC EPERM i miljön. Hela monorepots testsamling är därför inte verifierad.

### Verkliga källor

Proverna hämtades via HTTP den 20 oktober 2026:
1. https://www.upplands-bro.se/nyheter.html
2. https://www.upplands-bro.se/evenemang/
3. https://www.svenskakyrkan.se/kungsangen/aktuellt

- **`listingLinks` gav 0 poster på alla tre.**
  - Kommunens nyhets-URL slutar på `nyheter.html`, men artiklarna ligger under `/nyheter/`.
  - Kalendern `/evenemang/` länkar till `/evenemangskalender/evenemang/`.
  - Båda missar prefixkravet.
- **Kommunens inbäddade lista:**
  - `AppRegistry.registerInitialState` innehöll 382 artiklar, varav 5 från 13 oktober.
  - Listan lästes separat som diagnostik, utan att köra sidkod, och inte genom någon befintlig adapter.
- **Församlingssidan** gav beskrivande text. PDF och kalender kräver särskild hantering.
- **`extractArticle` på direktlänkade artiklar** gav rubrik, text och publiceringsdatum för 3 av 3:
  - `2026-10-20-mycket-kul-att-gora-pa-hostlovet` (806 tecken, 20 okt)
  - `2026-10-19-forandring-i-kommunens-ledning` (549 tecken, 19 okt)
  - `2026-10-16-forsta-riskerna---sa-skyddar-vi-unga-fran-kriminalitet` (2622 tecken, 16 okt)
  - Alla ligger under `https://www.upplands-bro.se/nyheter/nyheter-2026/`.
  - Att texten bevarades kontrollerades manuellt. Det är inte oberoende faktagranskning eller en live-Jev-bedömning.

### Datumfel

- **Fallet:** evenemangskalender/evenemang/2026-08-13-forfattarbesok-av-sara-nilsson-lokal-forfattare.html.
  - Listan anger evenemanget till 21 okt 2026 kl 19–20.30.
  - `extractArticle` gav `publishedAt` 2026-08-13 och inget fält för evenemangsstart. Tiden saknades också i texten.
- **Syntetiskt kontrollprov:** JSON-LD Event med både `datePublished` och `startDate` returnerade bara publiceringsdatumet.
- **Följd:** ett filter på publiceringsålder kan tappa framtida evenemang.

### Språk

- `similarity("Nya åar","Nya öar") === 1`, eftersom tokeniseringen tar bort åäö. Det bevisar en brist i hjälpfunktionen, inte att Jevs slutliga deduplicering faktiskt slår ihop nyheterna.
- `canonicalUrl` tar korrekt bort `utm_source` och fragment.

## Bedömning (Tobias och ChatGPT)

- **Värt att återanvända:**
  - Utvalda delar för insamling, artikelutvinning, dedupliceringsstruktur, checkpoints och loggar.
  - Återanvänd originalkoden vid exakt commit. Bygg inte om insamlaren, SDK:t, Jev-klienten eller durable-agent från beskrivningen.
- **Zeus förblir projekt- och budgetägare.**
- **Ingen färdig lösning finns för:**
  - kundisolering och inloggning;
  - Facebookgrupper;
  - avsnittsordning och segmenttid;
  - svenskt manus;
  - TTS och ljud;
  - Spotify.
- **Inte färdig flerklientsdrift:** API:t har client- och cron-token, och webbhubben saknar egen inloggning.
- **Säkerhet:** HTTP-hämtarens följning av omdirigeringar saknar synlig kontroll av interna adresser. Det måste utredas före kundangivna URL:er.

## Rekommenderat nästa beslut (inte beställt)

- **A.** En isolerad lokal källadapter för kommunens JSON och kalender, med separata `publishedAt`, `eventStart` och `eventEnd` i Europe/Stockholm.
- **B.** Unicode-säker matchning med svenska kontrollfall, och samma rubrik på olika orter och tider.
- **C.** Ett fast utvärderingsunderlag med relevanta och irrelevanta poster, dubbletter, gamla publiceringar och framtida evenemang.
- **D.** Därefter ett budgetbegränsat liveprov med verklig Jev och research. Det ska mäta kostnad per godkänd nyhet och redigeringstid.

Kostnad och faktisk redaktionell kvalitet är okända, eftersom ingen riktig Jev, LLM, Firecrawl, TTS eller Spotify kördes.

## Så återskapas provet

Kör i en separat katalog, inte i Zeus checkout. Observera att provet tar de senaste tre artiklarna och har en fast gräns vid 13 oktober. En senare hämtning kan därför ge andra artiklar och resultat. Provets historiska resultat ovan ändras inte.

1. `git init src && cd src && git fetch --depth 1 https://github.com/disler/pi-durable-news-agent.git 273b79bb8d3d8907cae9fbd6abd3da163ee2a343 && git checkout FETCH_HEAD`, och kontrollera sedan `git rev-parse HEAD`.
2. `mkdir -p evidence`. Hämta sedan med `curl -fsSL --max-time 25`:
   - nyheter.html till `evidence/kommun-nyheter.html`;
   - /evenemang/ till `evidence/kommun-evenemang.html`;
   - församlingens aktuellt till `evidence/forsamling.html`.
3. Ta fram `evidence/municipal-state.json` med skriptet nedan. Det använder `json.loads`, ingen eval.
4. Använd Node 24 eller senare. Kör `npm ci --ignore-scripts --no-audit --no-fund`.
5. Kör `node --import tsx pilot-local.ts`. Byt först `dir` mot den egna absoluta evidence-katalogen, med avslutande `/`.
6. Kör `npm run check`.
7. Kör `node --import tsx --test apps/dna-server-api/tests/*.test.ts`.
8. Kör `node --import tsx --test` med:
   - `apps/shared/packages/jev/tests/client.test.ts`, `command.test.ts` och `policy.test.ts`;
   - `apps/shared/packages/durable-agent/tests/*.test.ts`;
   - `apps/shared/packages/dna-sdk/tests/*.test.ts`.
9. **Författarbesöket:** hämta evenemangssidan direkt, kör `extractArticle` på den och jämför med datum och tid i kommunens kalender.

```python
import re, json
from pathlib import Path
p = Path("evidence/kommun-nyheter.html")
found = False
for match in re.finditer(r"AppRegistry.registerInitialState\('[^']+',({.*?})\);", p.read_text()):
    state = json.loads(match[1])
    if "articles" in state:
        Path("evidence/municipal-state.json").write_text(json.dumps(state, ensure_ascii=False, indent=2))
        found = True
        break
if not found:
    raise RuntimeError("Kommunens inbäddade nyhetslista hittades inte; strukturen kan ha ändrats")
```

Nedan följer ChatGPTs provskript `pilot-local.ts` i sin helhet. Det är ett diagnostiskt prov, inte en produktionsadapter. Den enda ändringen är att `dir` är utbytt mot en platshållare.

```ts
import {readFileSync,writeFileSync} from 'node:fs';
import {execFileSync} from 'node:child_process';
import {parseHTML} from 'linkedom';
import {listingLinks} from './apps/dna-server-api/src/news/sources/webpage.ts';
import {extractArticle} from './apps/dna-server-api/src/news/extract.ts';
import {canonicalUrl} from './apps/dna-server-api/src/db/repos/sources.ts';
import {similarity} from './apps/dna-server-api/src/news/sweep-task.ts';
const dir='<absolut evidence-katalog>/';
const sources=[
 {file:'kommun-nyheter.html',url:'https://www.upplands-bro.se/nyheter.html'},
 {file:'kommun-evenemang.html',url:'https://www.upplands-bro.se/evenemang/'},
 {file:'forsamling.html',url:'https://www.svenskakyrkan.se/kungsangen/aktuellt'}
];
const result:any={checkedAt:new Date().toISOString(), sources:[],articles:[],probes:[]};
for(const s of sources){
 const html=readFileSync(dir+s.file,'utf8');
 const {document}=parseHTML(html);
 const discovered=listingLinks(html,s.url);
 const links=[...document.querySelectorAll('a[href]')].map(a=>({title:a.textContent?.trim().replace(/\s+/g,' '),url:new URL(a.getAttribute('href')!,s.url).href}));
 const articles=links.filter(a=>a.url.includes('/nyheter/nyheter-'));
 const structured=[...document.querySelectorAll('script[type="application/ld+json"]')].map(n=>n.textContent);
 result.sources.push({...s,bytes:Buffer.byteLength(html),builtinLinks:discovered.length,discovered:discovered.slice(0,8),newsLinksVisible:articles.length,visibleNews:articles.slice(0,8),structured,extracted:extractArticle(html,s.url)});
}
const state=JSON.parse(readFileSync(dir+'municipal-state.json','utf8'));
result.manualSourceInspection={method:'JSON parsed from public AppRegistry.registerInitialState; independent diagnostic, not built-in discovery',totalArticles:state.articles.length,recent:state.articles.filter((a:any)=>a.published>='2026-10-13').map((a:any)=>({title:a.title,url:new URL(a.URL,sources[0].url).href,published:a.published}))};
const urls=state.articles.slice(0,3).map((a:any)=>new URL(a.URL,sources[0].url).href) as string[];
for(const [i,url] of urls.entries()){
 try{
  const file=`article-${i}.html`;
  execFileSync('curl',['-fsSL','--max-time','25',url,'-o',dir+file]);
  const html=readFileSync(dir+file,'utf8');
  result.articles.push({url,file,...extractArticle(html,url)});
 }catch(e){result.articles.push({url,error:String(e)});}
}
result.probes.push({name:'tracking URL dedupe',input:'https://www.upplands-bro.se/nyheter/x.html?utm_source=test#main',output:canonicalUrl('https://www.upplands-bro.se/nyheter/x.html?utm_source=test#main')});
result.probes.push({name:'Swedish distinct words',pair:['Nya åar','Nya öar'],similarity:similarity('Nya åar','Nya öar')});
result.probes.push({name:'event date extraction synthetic control',output:extractArticle('<html><head><title>Konsert i Kungsängen</title><script type="application/ld+json">{"@type":"Event","name":"Konsert","datePublished":"2026-09-01","startDate":"2026-10-25T18:00:00+01:00"}</script></head><body><article><h1>Konsert i Kungsängen</h1><p>Den 25 oktober 2026 ordnas en konsert i Kungsängen. Fri entré.</p></article></body></html>','https://example.test/event')});
writeFileSync(dir+'pilot-results.json',JSON.stringify(result,null,2));
console.log(JSON.stringify({sources:result.sources.map((s:any)=>({url:s.url,builtinLinks:s.builtinLinks,visibleNews:s.newsLinksVisible,textChars:s.extracted.text.length,publishedAt:s.extracted.publishedAt})),articles:result.articles.map((a:any)=>({url:a.url,title:a.title,chars:a.text?.length,publishedAt:a.publishedAt,error:a.error})),probes:result.probes},null,2));
```
