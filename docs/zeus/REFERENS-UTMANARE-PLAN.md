# Plan: referensfall, teardown och utmanare

Tobias 2026-12-21, ordagrant: "bra, då kör vi, lägg upp en plan för detta. Här skulle jag gärna vilja också att
zeus kan använda subagenter som utmanar zeus på kvalite, leverans och g enomförande så att denne optimerar sin
output". Tidigare samma dag: "ja" till steg 1 (teardown med webbläsare och skärmbilder), och "här är det ju viktigt
att vi kan referea zeus till om vi känner till något referens case vi vill ta de bästa delarna från".

Läget avläst 2026-12-21 (main 679e8f4, G0 med SELECT): `forslagspanel.skugga=true`, `panel.pa=false` (idérådets
specialister, 469), `kravprov.aktiv=true`, `flodesprov.aktiv=true`, `brytare.lage=pa`. Fältet `alternativ` i
produktförslag (466) finns men 0 av 4 förslag har det. Ingen del av Zeus frågar i dag hur andra har löst samma sak.

## Princip

- **Elefanten** samlar allt sammanhang: teardown av referenser, förslaget, kraven.
- **Guldfisken** läser utan sammanhang och prövar. Det som bara elefanten ser stryks eller blir antagande.
- **Utmanare** ger fynd med belägg, aldrig beslut. Varje fynd motbevisas av en annan modell innan det räknas
  (som i förslagspanelen och `goldfish-granskning`). pm, EM och Tobias beslutar som förut.
- **Tobias referenser går först.** Zeus egna referenser fyller på, högst 3 per förslag sammanlagt.
- **Inget dubbelt.** Utmanarna är linser i mekanismer som redan finns, inte nya agenter bredvid dem.

## Utmanarna, kopplade till det som finns

| Utmanar | Frågar | Bygger på | Nytt |
|---|---|---|---|
| Kvalitet | Vad gör referensen som vi saknar krav för? Vad lovar vi som ingen referens klarar? | Förslagspanelen 450 (guldfisk, motbevis, spårrekord) | En referenslins: guldfisk 2 med referensernas skärmbilder |
| Leverans | Kan planen levereras inom tid och budget? Vilket krav saknar väg till ett prov? | Planprovet H3 och idékö 49, brytaren 443, stilleståndet 434 | Ingen ny mekanism; H3 byggs med en motbevisrunda |
| Genomförande | Klarar vår produkt samma flödesprov som referensen? Vad kostade det per godkänt resultat? | Flödesprov 437, kravprov 435, H6 | Flödesprovet körs också mot referensen; H6-vyn visar utfallet |

## Ordning

0. **Pro-förslaget godkänns först** (pågår, migration 495). Inget nedan får fördröja det.
1. **Teardown steg 1** (denna PR): `scripts/teardown.py` och `teardown.yml`, för hand. Se
   [`TEARDOWN.md`](TEARDOWN.md). Ryms i frysningen: verktyg utan grind, migration eller roll.
2. **Pilot för hand på Elpriskollen Pro**, när förslaget är godkänt: Tobias referens om han ger en, annars två av
   Zeus egna. Claude gör elefant, guldfisk 1 och guldfisk 2 som underagenter och lämnar högst 5 krav med belägg.
   Ett lånat flöde blir ett flödesprov som körs mot både referensen och Pro. Ryms i frysningen.
3. **Beslut efter piloten** (Tobias): om minst ett krav från piloten godtas, byggs i ordning
   (a) referensfält per projekt i Kommandobryggan (adress plus vad Tobias gillar),
   (b) ett teardown-uppdrag före förslaget som fyller `alternativ`,
   (c) referenslinsen i förslagspanelen. Kräver undantag från frysningen (ny tabell, ny roll, ny lins).
4. **Utmanarna i kedjan:** förslagspanelen från skugga till på enligt sin plan (två veckor eller tio förslag),
   H3 med leveransutmanaren, och genomförandeutmanaren när 437 har körts mot en referens. Kräver undantag och H7:s
   torrkörning före varje påslag.

## Kostnad (gissning, inte mätt)

- Teardown i Actions: gratis (publikt repo, standardrunner).
- Elefantens analys med en modell som läser bilder: cirka 3–8 kr per referens. Guldfiskarna: cirka 0,5–2 kr var.
- Förslag: tak 20 kr per förslag för referenser och utmanare tillsammans. Taket är Tobias beslut.

## Mätpunkter (före och efter, per förslag)

1. Hur ofta Tobias trycker Ändra per förslag.
2. Stopp- och viktiga fynd i förslagspanelen, och hur många som motbevisas.
3. Kravprov gröna på första försöket (435).
4. Krav från referenser som överlever till release, och flödesprov där vi klarar det referensen klarar.
5. Kronor per godkänt resultat (H6).

En utmanare vars fynd motbevisas oftare än de bekräftas efter cirka 20 förslag tas bort eller byter modell
(spårrekordet i förslagspanelen).

## Risker

- **Villkor och upphovsrätt:** bara öppna sidor, villkoren lästa före körning, inget kopierat uttryck
  ([`TEARDOWN.md`](TEARDOWN.md)).
- **Påhittade fakta om referenser:** varje påstående märks belagt eller antagande, och guldfisk 1 stryker det den
  inte ser.
- **Fler steg och mer kostnad i en förslagskedja som redan faller:** därför piloten först och inget i kedjan förrän
  den visat effekt.
- **Publikt repo:** vilka referenser ett projekt studerar och vad som lärts skrivs i Zeus-private.
