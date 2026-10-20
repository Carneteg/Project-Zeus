# AI Lokalnyheter — granskat återbrukspaket, 2026-10-20

Det här är körbar komponentkod och ett tekniskt prov inför produktbygget i Zeus.
Det är **inte** en driftsatt poddtjänst. Ingen AI-röst, modell, faktisk lokal
nyhetsinsamling, uppladdning eller mottagning hos Spotify har verifierats här.
Alla nyheter och ljudtoner i provet är syntetiska. Inga betalda API-anrop gjordes.

## Kör direkt

Python 3.11+ samt ffmpeg/ffprobe på PATH. Inga nya Pythonpaket eller nycklar krävs.
Kör från den här katalogen; samma kommandon fungerar i en isolerad molnrunner.

```bash
python -m unittest discover -s tests -v
python -m localnews --feed fixtures/news.xml --source fixtures/source.json --now 2026-10-20T12:00:00+00:00 --output draft.json
```

CLI:t sorterar bort en dubblett och en gammal artikel och skapar ett svenskt,
källbundet manusutkast. Det är avsiktligt för kort för 10–15 minuter och får
status `needs_editorial_adjustment`. Det fylls aldrig ut med påhittade fakta.
En existerande utdatafil skrivs inte över.

| Leverans | Innehåll |
| --- | --- |
| `REVIEW.md` | Bedömning av alla sju repon, kodfynd, val och licensläge |
| `INTEGRATION.md` | Konkret inkoppling för Claude/Zeus och kvarvarande acceptansprov |
| `sources.lock.json` | Låsta commit-ID:n, syntaxkontroll och licensfingeravtryck |
| `localnews/core.py` | RSS/Atom, ort, datum, källstatus, rättigheter, dubbletter, körschema och utkast |
| `localnews/text.py` | MIT-anpassad Markdown-tvätt och egen UTF-8-säker uppdelning |
| `localnews/audio.py` | Riktig avkodning, sammanfogning, MP3 och uppmätt speltid |
| `localnews/rss.py` | Svensk RSS med verkligt angiven filstorlek, stabilt GUID och bevarad historik |
| `tests/` | Regressioner och riktiga ffmpeg-prov; inga modellmockar räknas som AI-leverans |
| `evidence/` | Körresultat, isolerade uppströmsprov, miljö och syntetiskt manus |
| `tools/probe_upstream.py` | Återskapar utvalda fynd mot separata, låsta källkopior |
| `tools/make_media_proof.py` | Reproducerbart 10-minuters syntetiskt ljudprov och RSS-förhandsvisning |
| `licenses/` | Bevarad full MIT-text för den enda kodanpassning som distribueras |

## Avgränsningar

- `Source.access`, `rights_confirmed` och ort kommer i provet från uttrycklig
  fixturdata. Produktionsadaptern måste läsa betrodda serverposter och visa
  faktiskt åtkomstkvitto. En sparad länk är inte verifierad åtkomst.
- URL-funktionen gör bara syntaxkontroll. Den hämtar ingen webbdata och
  skyddar inte en separat HTTP-klient mot DNS-rebinding. Produktion behöver
  tids- och storleksgränser, verifierade publika IP:n och säkra redirects.
- Exakt dubblettkontroll finns. Semantisk likhet, innehållsverifiering och
  redaktionell faktakontroll är inte implementerade.
- Manusets speltid är en uppskattning på 150 ord/minut. Bara ffprobe-kvittot
  ger uppmätt ljudtid; varken beräkningen eller tonprovet verifierar tal.
- `cache_key` ger stabil nyckel inklusive modell/röst/inställningar, men
  är inte en beständig cache, checkpointdatabas eller parallellitetsspärr.
- RSS-byggaren är en ren serializer. Den kontrollerar inte att en angiven
  ljudadress är uppladdad, offentligt åtkomlig eller redaktionellt godkänd.
- Ingen kundportal, auth/RLS, annonsgranskning, schemaläggare, modellväxel,
  TTS-leverantör eller Spotify-integrering installeras genom detta paket.
- Rootlicenser gäller inte automatiskt modellvikter, röstprov, musik,
  artiklar eller andra tillgångar. Inga sådana uppströmsfiler distribueras.

## Kodursprung

En mindre Markdown-rensare har anpassats från
`The-Data-Galaxy/news-podcast-generator` på låst commit enligt registret,
med full MIT-text och angivet ursprung. Övrig produktkod är nyskriven.
Repon utan klar fulltextlicens används som arkitekturreferenser och testas
isolerat; deras källkod följer inte med paketet. Detta paket ändrar inte
Zeus kärnkod, budget, workerberoenden, SQL, byggflagga eller driften.
