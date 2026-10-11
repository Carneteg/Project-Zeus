# Elprisjämförelse — steg 2 och 3: data, kalkylator och sajt

Zeus första projekt. Sajten visar dagsfärska elpriser för SE1–SE4 och ärligt
rangordnade elavtal; intäkten är affiliateprovision. Det här steget hämtar,
kontrollerar och räknar. **Det publicerar ingenting.**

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

## Öppet efter researchen (2026-10-11)

- Vilka elbolag som har affiliateprogram ligger bakom inloggning hos
  nätverken (Adtraction, Awin, Addrevenue). Att registrera Refraim AB som
  publicist är ett ägarbeslut.
- Elbolagens påslag och avgifter: ingen öppen källa verifierad ännu.
  Elpriskollen (Ei) är närmaste kandidat. `offers.json` förblir tom tills
  en källa är verifierad.
- Konsumentverkets vägledning om märkning av affiliatelänkar kunde inte
  läsas (404). Ska läsas före lansering.
