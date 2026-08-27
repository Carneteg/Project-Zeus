# AI growth systems som tjänst (istället för enskilda automationer)

Detta är Milstolpe 1 för en smal nisch: lokala redovisningsbyråer. Programmet läser en lokal CSV med leads, poängsätter varje lead med fasta regler, skriver utkast för uppföljning och innehåll, och lägger allt i en lokal granskningskö.

## Vad v1 gör

- Läser `leads.csv` om den finns, annars `leads-example.csv`
- Poängsätter varje lead med deterministiska regler i `rules.py`
- Motiverar poängen och anger avvisningsskäl när regler stoppar ett lead
- Skapar ett uppföljningsutkast och ett innehållsutkast för varje lead
- Skriver `review-queue.csv` där varje rad får status `Väntar på godkännande` eller `Avvisad`
- Skriver en kort sammanfattning till terminalen

Ingen rad kan få status som betyder skickat, kontaktat eller publicerat. Inga API-anrop, inga nycklar, inga nätverksanrop och ingen auto-godkännande finns i v1.

## Filer

- `run.py` — hela flödet
- `rules.py` — regler, avvisningsskäl och skydd mot auto-godkännande
- `leads-example.csv` — exempeldata med 12 påhittade leads
- `review-queue.csv` — genereras när programmet körs

## Exakt kommando för att köra

Kör detta i produktmappen:

```bash
python run.py
```

## Vad man ska se

Programmet ska:

1. läsa in lika många leads som finns i CSV-filen
2. skapa `review-queue.csv` med samma antal rader som inputfilen
3. visa antal kompletta ärenden, antal som väntar på godkännande och antal avvisade
4. visa `Acceptanstest: GODKÄNT` när kraven för Milstolpe 1 är uppfyllda

## Begränsningar i v1

- Endast regelbaserad poängsättning och mallbaserade utkast
- Endast lokal filinläsning från CSV
- Ingen UI för manuell granskning, bara CSV-kö
- Ingen historik, ingen deduplicering och ingen faktisk outreach
- Ingen publicering eller utskicksfunktion alls

## Nästa steg

- Lägga till bättre validering och normalisering av inkommande leadsfält
- Lägga till enkel deduplicering så samma bolag eller e-post inte hamnar flera gånger i kön
- Lägga till separata mallar per undertyp i nischen
- Lägga till lokal CLI-flagga för att välja inputfil explicit
- Lägga till tester för regler, CSV-format och acceptanskriterier


## v2 — AI-läge och pilot

- `python run.py` — som förut: regler och mallar, helt utan nätverk.
- `python run.py --ai` — poäng, avvisning och status sätts fortfarande av
  reglerna, men motivering, uppföljningsmejl och innehållsutkast skrivs av
  AI:n utifrån leadets egna fält och `offer-context.md`. Kräver
  `OPENAI_API_KEY` i repo-rotens `.env` (läses lokalt, skrivs aldrig ut).
  Misslyckas ett AI-anrop används mallen för det leadet — kön blir aldrig tom.
- `offer-context.md` — erbjudande, ton och förbjudna påståenden. Redigera
  fritt; det är prompten. Byt nisch här + i `rules.py` när piloten byter.
- `sales/pilot-erbjudande.md` — pris, pilotupplägg och demo-manus.

**Riktiga leads:** lägg dem i `leads.csv` (används automatiskt före
exempelfilen). `leads.csv` och `review-queue.csv` är git-ignorerade —
riktig kunddata lämnar aldrig maskinen och hamnar aldrig i repot.
