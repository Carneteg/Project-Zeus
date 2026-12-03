# Elpriskollens sidvisningar i projektrapporten

Codex levererar ett skrivskyddat rapportuttag per projekt och fast tidsfönster. Använd den befintliga ägarens PostgreSQL-anslutning. Uttaget installerar inga objekt och lämnar endast projekt, tidsgränser, status och aggregerade antal. Tidpunkterna anges i UTC. Från är exklusivt och till är inklusivt.

```sh
sh scripts/projekt_besok_underlag.sh \
  34892b56-244f-4bb0-b2f0-b39827af8644 \
  2026-11-24T17:00:00Z 2026-12-01T17:00:00Z
```

Det skrivfria uttaget den 1 december 2026 för intervallet ovan gav **5 råa sidvisningar**. **3** hade ett matchande besöks-ID i samma projekts 376-kvitton. **2** förblev oklassificerade. **Verifierade kunder är okänt**, även vid noll sidvisningar. En gammal eller kopierad UTM-markör räcker aldrig för att identifiera ett tekniskt prov. Ett kvitto kan förklara ett besök även när andra delar av leveransen pågår. En senare tillkommen kvittolänk kan förklara en äldre sidvisning vid ny avläsning. Den ursprungliga sidvisningen står kvar.

**Claude äger nästa inkoppling i den ordinarie rapportvägen under #1243.** Återanvänd samma projekt/fönster och uppdelning i 091:s ägarvy och projektrapporten. Behåll befintliga fält, RLS, källvärden och tidigare publicerade rapporter. Visa okänt vid saknat underlag eller kundbevis. Ägarens tidigare råa mått och det klassificerade resultatet ska kunna läsas för exakt samma urval. Verifiera med SQL- och omstartsprovet i #1248 innan inkopplingen. Uppdraget är förberett för Claude. Mottagningskvitto och produktionsinkoppling är öppna.

Provningen använder 376:s befintliga driftlika PG16-klon och ordinarie CI-slutprov 376. Det ordinarie 376-provet binder ett tekniskt besök. Två extra order använder 376:s riktiga bedömning, syntetiska 091-rader och varsin kvittonyckel. Motproven använder avsiktligt felaktiga relationer endast i den borttagna klonen. Två separata ägarprocesser kör själva rapportklienten på samma data. De provar också ett främmande projekt, en främmande läsare, en dubbel referens, kopierad markör, köpklick, tomt urval och gränstidpunkterna. #1229:s tekniska K4-mottagning ligger i en separat tabell och skriver inga sidvisningar till detta uttag.

[Arbetsbeställning](https://github.com/Carneteg/Project-Zeus/issues/1243) · [Källkod och prov](https://github.com/Carneteg/Project-Zeus/pull/1248)
