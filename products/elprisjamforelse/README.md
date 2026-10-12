# Elprisjämförelse — data, kalkylator, sajt och daglig publicering

Zeus första projekt. Sajten visar dagsfärska elpriser för SE1–SE4 och ärligt
rangordnade elavtal. Allt dagligt arbete sköts av kod och agenter; se
reglerna nedan för vad som publiceras automatiskt.

## Köra

    python run.py                    # hämta och räkna: out/facts.json
    python build_site.py             # bygg sajten: out/site/index.html
    python build_site.py --utan-ai   # bygg utan AI-text (kodens egna meningar)
    python -m unittest discover -s tests   # 31 tester, ingen nätverks- eller API-trafik

`build_site.py` använder `ANTHROPIC_API_KEY` från repo-rotens `.env` om den
finns. Skribent: `claude-sonnet-5-5`, granskare: `claude-haiku-5-5`
(byts med `ELPRIS_WRITER_MODEL` / `ELPRIS_JUDGE_MODEL`).

Resultatet hamnar i `out/facts.json`. Hämtade dygn sparas i `data/spot/`
(passerade dygn ändras inte, så de hämtas bara en gång). Båda mapparna är
git-ignorerade.

## Provuppgifter (spec 0.4)

`prov/skriva.json` och `prov/granska.json` innehåller 10 provuppgifter var med facit, för de två klasser flödet använder.

- **skriva** (skribenten): godkänd när kodvalidatorn `review.check_sections` säger ja och texten använder de viktigaste platshållarna. Krav: minst 9 av 10.
- **granska** (AI-domaren): 5 texter som stöds av fakta och 5 med ett inplanterat fel (fel riktning, påhittad siffra, orsak, ekonomiskt råd, fel timme och prognos). Krav: minst 9 av 10 och **inget falskt ja**.

    python prov.py --klass skriva --modell claude-sonnet-5-5          # bara utskrift
    python prov.py --klass granska --modell claude-haiku-5-5 --spara  # skriver zeus_modell_godkannande

- Provet kör samma funktioner som produktionen.
- `--spara` skriver utfallet med `promptversion` (ett avtryck av systemprompt och uppgifter), så att det syns när ett godkännande gäller en gammal prompt.
- En hel körning kostar cirka 2 kr (Sonnet för skriva, Haiku för granska).
- `tests/test_prov.py` prövar uppgifter, facit och bedömning utan API-trafik.

## Filer

| Fil | Gör | AI? |
|---|---|---|
| `spot.py` | Hämtar spotpris från Elpriset just nu och kontrollerar varje rad | nej |
| `calc.py` | Tidsviktade snitt, billigaste/dyraste timme, årskostnad, rangordning | nej |
| `facts.py` | Skriver `facts.json`: värde, visningstext, enhet, källa, datum, metod | nej |
| `run.py` | Kör kedjan; skriver ingen ny facts.json om något dygn fallerar | nej |
| `writer.py` | Skribenten (Claude): skriver ord med platshållare, aldrig tal; plus kodens reservtext | ja |
| `review.py` | Granskaren: kodvalidator (siffror, räkneord, platshållare, löften, länkar) och AI-domare | delvis |
| `sidbyggare.py` | Mallar och bygget; varje siffra på en färdig sida måste komma från facts.json | nej |
| `build_site.py` | Kör steg 3; byter ut sajten i ett steg eller inte alls | nej |
| `prov.py` | Provuppgifter (0.4): kör skribent och domare mot facit, sparar godkännandet | ja |
| `offers.json` | Elbolagens avtal. **Tom** tills priserna hämtats från en verifierad källa | – |

## Regler som koden håller

- Rader med fel form, hål i tidsserien, saknad tidszon eller pris utanför
  −2…30 kr/kWh stoppar körningen. Negativa spotpriser är tillåtna.
- Snitt är tidsviktade, så kvarts- och timpriser och dygn på 23/25 timmar
  (sommartidsbyten) räknas rätt. Källans `time_end` har fel tidszon på raden
  där klockan ställs tillbaka; därför slutar varje intervall där nästa börjar.
- Ett avtal jämförs bara om det har https-källa, är kontrollerat de senaste
  14 dagarna och har rimliga värden. Avvisade avtal listas med skäl.
- Årskostnad = elhandel inkl. 25 % moms, exkl. nätavgift och energiskatt
  (de är lika oavsett elavtal). Rangordningen bygger bara på kostnaden;
  fältet `affiliate` läses aldrig av kalkylatorn.

## Så stoppas hallucinationer (steg 3)

1. Skribenten får aldrig skriva en siffra, ett räkneord, procent, öre eller
   kronor. Varje tal är en platshållare som `{spot.SE3.idag.snitt}`.
2. Kodvalidatorn underkänner text med siffror, okända platshållare (även ett
   annat elområdes), löften och ekonomiska råd, "billigaste" om annat än
   timmen, länkar och html.
3. AI-domaren läser den ifyllda texten mot fakta. Bara ett tydligt ja räknas.
4. Underkänd eller saknad AI-text ersätts av kodens egna meningar, så sajten
   uppdateras ändå. Skälet loggas i `out/granskning.json`.
5. På varje färdig sida måste varje siffra komma från facts.json (eller
   elområdenas namn SE1–SE4). Länkar får bara gå till egna sidor och källan.
   En sida som inte klarar det stoppar hela bygget; förra sajten ligger kvar.

## Avtalsformat (`offers.json`)

    {"supplier": "…", "contract": "rörligt" | "fast", "zones": ["SE3"] | "alla",
     "paslag_ore_per_kwh": 4.9,          // rörligt
     "fast_pris_ore_per_kwh": 89.0,      // fast
     "manadsavgift_kr": 39, "moms_inkluderad": true,
     "source_url": "https://…", "checked_at": "2026-10-11", "affiliate": false}

## Projektets regler (ägarbeslut 2026-10-11, bindande)

1. **Inget bolag.** Refraim AB används inte i det här projektet, varken för
   konton, avtal eller på sajten. Ett test (`tests/test_regler.py`) stoppar
   bolagsnamnet i källkoden och på varje byggd sida.
2. **Publiceringsmandat bara för elprissajten.** Den dagliga uppdateringen
   (nya priser, ny granskad text) publiceras utan att fråga ägaren. Mandatet
   gäller inget annat projekt och ingen annan kanal.
3. **Kod och regler kräver ägarens klick.** Den automatiska publiceringen får
   bara skriva mappen `published/`. Ändringar i kod, mallar, granskningsregler
   och i den här filen går via en commit som ägaren har bett om.
4. **Ingen domän, ingen affiliate.** Sajten går live på Vercels gratisadress,
   utan annonslänkar. Varken domänköp eller affiliateavtal görs utan nytt
   beslut, och affiliate får i så fall inte gå via Refraim AB.
5. **Fel publiceras aldrig.** Fallerar ett test, en datakontroll eller
   sidkontrollen skrivs ingenting, och förra versionen ligger kvar.

## Så publiceras sajten (steg 4)

`.github/workflows/elpris-publicera.yml` körs av GitHub två gånger om dygnet,
00:15 och 13:45 svensk vintertid (en timme senare sommartid): efter
dygnsskiftet, och efter att morgondagens priser kommit. Det kan också startas
för hand under Actions.

1. Alla produkttester körs.
2. `run.py` hämtar och kontrollerar priserna och skriver `out/facts.json`.
3. `build_site.py --utan-ai` bygger sajten och kontrollerar varje sida.
4. Den färdiga sajten kopieras till `published/` och committas på `main`.
   Bara den mappen.
5. Vercel-projektet `elpris-idag` (Root Directory `products/elprisjamforelse/published`)
   publicerar mappen som den är, utan eget bygge.

AI-texten är avstängd i den automatiska publiceringen tills två saker finns:
en API-nyckel i GitHub-hemligheterna och att kostnaden räknas in i Zeus
budgetliggare. Fram till dess skriver koden texten, och den klarar samma
granskning.

## Öppet

- Elbolagens påslag och avgifter: ingen öppen källa är verifierad ännu.
  Elpriskollen (Ei) är närmaste kandidat. `offers.json` förblir tom tills en
  källa är verifierad, och avtalsjämförelsen visas inte.
- Konsumentverkets vägledning om märkning av affiliatelänkar kunde inte
  läsas (404). Den behövs först om affiliate någon gång blir aktuellt.
