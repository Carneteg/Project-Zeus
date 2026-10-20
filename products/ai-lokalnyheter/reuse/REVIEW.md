# Sju poddrepon: värde för AI Lokalnyheter

Granskning 2026-10-20. Låsta versioner finns i `sources.lock.json`.
Bedömningen avser produktkraven i Zeus #86 och Tobias beställning av
lokalnyheter från senaste veckan samt kommande evenemang i en 10–15 minuters
podd. #86 skiljer beställda funktioner från kompletteringsförslag; paketets
prov innebär inte att förslagen har blivit godkända produktkrav.

| Repo | Värdefullt | Faktiskt granskat/testat | Beslut |
| --- | --- | --- | --- |
| [PersonaPod](https://github.com/treynorman/PersonaPod) | Kedjan RSS → artikel → sammanfattning → persona → ljud → RSS; bakgrundsmixning | `utils/news.py`, `tts.py`, `cloud.py`, `podcast.py`, containerhantering och tester. Två isolerade defekter reproducerade: tom RSS-historik vid befintligt GUID och en chunk-loop som hänger på långt ord. Hämtningen kan också gå utanför antalet RSS-poster. | MIT i fulltext. Använd arkitekturmönster men importera inte appen. Lokal GPU, global containerstoppning, röstkloning och privilegierad Dockerstart passar inte Zeus molnmodell. |
| [fayad-abbasi/ai-podcast-generator](https://github.com/fayad-abbasi/ai-podcast-generator) | Starkaste referensen för delad pipeline, källadaptrar, strukturerade scheman, två röster, tester och CI | README samt selekterad pipeline-, TTS-, ljud-, RSS-, diff-, schemakod och två testfiler via GitHub. Sju Pythonfiler syntaxkontrollerade. Isolerade prov visar överstor UTF-8-chunk på långt ord och att 1/4 misslyckade ljuddelar kan ge framgång med tom fil. Speltiden räknas från filstorlek, inte avkodad media. | Ingen licensfil i granskade fullständiga källträdet. Kopiera inte implementationen ännu. Återskapa gränssnitten med egen kod. Full kloning av repot med över 1 GB media avbröts av timeout; inga mediefiler behövs. |
| [manumezog/ai-podcast-pipeline](https://github.com/manumezog/ai-podcast-pipeline) | Tydliga delsteg, återstart, dedup mellan avsnitt, två röster och ffmpeg | Pipeline, publicerare, TTS, retry och seen-URL-kod granskade. Persistensprovet för seen-URL fungerar. Statisk granskning visar att publicerarens dry-run skriver samma sentinel som en verklig publicering sedan spärras av. Dry-run gör dessutom manuskommentarer via leverantörskod. | README säger MIT men full licensfil saknas. Använd mönster, ingen direkt kodimport. Ta inte över kostnadstabellen, autouppladdningen, NewsAPI/F5/Modal eller antagandet att RSS betyder verifierad plattformsleverans. |
| [AI_RSS](https://github.com/jeanphilippeLab/AI_RSS) | Käll-/ämneshantering, segment, relation mellan avsnitt och artiklar, cache och rankning | Ingest, auth, RSS, TTS, modell- och routestruktur. Isolerat prov visar att `Järfälla öppnar på lördag` blir `Jrflla ppnar p lrdag`. Auth innehåller automatisk demo-inloggning och snabb SHA-256-hashning; RSS använder localhost och enclosure length 0. Dedupfråga mot innehållshash saknar användarfilter. | README hänvisar till MIT/LICENSE men fulltextfil saknas. Ingen direkt import. Återskapa koncept ovanpå produktens granskade behörigheter; kopiera inte auth, databas, demoanvändare eller Unicode-tvätt. |
| [ShreyaasAI/ai-podcast-generator](https://github.com/ShreyaasAI/ai-podcast-generator) | Enkel källa → stil/längd → strukturerad dialog → två talare | Streamlit-flöde, scriptgeneratorer och Kokoro-ljudkod. Isolerat prov visar att en misslyckad mittdel hoppas över och två av tre ljuddelar returneras. Valet 10 minuter är prompttext, ingen uppmätt garantitid. Standardrösterna är engelska. | Ingen licensfil. Använd UX- och segmentidéerna, ingen kodimport. Streamlit-/Ollama-/Kokoroapparna är inte verifierad svensk molnproduktion. |
| [Ctrl_Alt_Discuss](https://github.com/Constantin-Hentgen/Ctrl_Alt_Discuss) | Manus i intro, utveckling och avslut; separata personas; redaktionell kontroll | RSS, manus, personas, soundfile och dependencyfil. Statisk kontroll bekräftar VPN-rotation och oändliga retryloopar vid leverantörsgränser. Interaktiv `input()` blockerar obemannad körning. | Ingen licensfil. Ingen implementation återanvänds. Ersätt sessionsfrågor med beständiga granskningsstatusar och respektera kvot/backoff. VPN-koden kördes aldrig. |
| [news-podcast-generator](https://github.com/The-Data-Galaxy/news-podcast-generator) | Litet arbetsrum för källor, manus, shownotes, ljud och RSS; enkel CLI | Hela arbetsbänksskriptet och MIT-licensen. Isolerat CLI-prov visar att RSS skapas med length 0 när ljudfilen saknas. Standard är kinesisk röst/språk, och RSS-exporten skriver ett avsnitt utan att behålla äldre. | Bästa lilla kodåterbruket. Markdown-rensaren anpassas med MIT-notis. RSS/ljudgrindar skrivs om och testas; inget fullapp-importeras. |

## Vad paketet faktiskt bevisar

| Prov | Bevis | Begränsning |
| --- | --- | --- |
| Syntax | 86 utvalda/hela-repo Pythonfiler parsas i de låsta källkopiorna | Importer, beroenden och API-kompatibilitet kan fortfarande fallera |
| Uppströmsprov | 10 kontroller: 8 isolerade körprov och 2 statiska kontroller; 7 defekter reproducerade | Inga hela uppströmsappar, modeller eller externa API:er körda |
| Egen komponentkod | 35 regressioner, inklusive faktisk ffmpeg-sammanfogning och avkodning | Inte kundportal, språk-/röstkvalitet eller verklig nyhetsinhämtning |
| Offlineflöde | RSS-fixtur → datum/ort/källa → dedup → källbundet svenskt manus | Material och åtkomststatus är uttryckliga fixturer |
| Långt ljudprov | Riktig syntetisk 10-minuters MP3, ffprobe och full avkodning, byteantal i förhands-RSS | Toner, inte tal. Ingen offentlig fil eller Spotify-mottagning |

## Rekommenderat bygge

Behåll Zeus befintliga kontrollplan och modellväxel. Låt produkten få egna,
avgränsade adaptrar för källor, manus, TTS, ljudlager och RSS. Ingen av
referensapparnas schemaläggare, betalningar, hemlighetshantering eller
publiceringsgenvägar ska ersätta Zeus mandat-/budgetgrindar.

Den största vinsten är delsteg och tydliga kontrakt, inte att kopiera ett
helt hobbyprojekt. Manus och ljud måste versionsbindas; ett enda saknat
talstycke ska stoppa hela avsnittet, och en RSS-fil är inte ett
publiceringskvitto. Varken exempelkodens kostnader eller marknadsföringstext
räknas som verifierat resultat.
