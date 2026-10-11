# Elprisjämförelse — steg 2: datahämtare och kalkylator

Zeus första projekt. Sajten visar dagsfärska elpriser för SE1–SE4 och ärligt
rangordnade elavtal; intäkten är affiliateprovision. Det här steget hämtar,
kontrollerar och räknar. **Det publicerar ingenting.**

## Köra

    python run.py                                  # alla elområden, 30 dygns historik
    python run.py --zones SE3 --date 2026-10-11 --days 0
    python -m unittest discover -s tests           # 21 tester, ingen nätverkstrafik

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
