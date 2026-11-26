# Kommandobryggan: varför det är svårt att se vad som ska göras

Underlag: ägarens skärmbilder 26 november (bild 32–38 och beskrivningen av "Steg och fasgrind") och koden i `sites-admin/v3/src/`. Radnummer är ungefärliga.

Kort sagt: bryggan visar hur Zeus är byggt, inte vad ägaren ska göra. Samma läge visas på många ställen, men svaret går bara att lämna på ett av dem, och det stället pekas inte ut.

## Sex grundproblem

**1. Beslut syns på många ställen men går bara att besvara på ett.**
Ett beslut kan dyka upp i menyn (Väntar på dig), i Beslutskön, i portföljens ruta "Väntar på dig · 1", i den gula rutan "Behöver dig i …" på varje områdesflik och i projektets "Just nu". Bara Beslutskön har knappar, och bara för en av källorna.
- `js/41-beslut.js` rad 87–113: Ja/Nej ritas bara när `kalla==='agarbeslut'`. Övriga får en länk ("Öppna idén →", rad 111) till en annan vy. Det är kortet i bild 32: etiketterna PROJEKT, IDÉ ATT GODKÄNNA och STOPPA, en länk som inte leder till något svar, och "Detaljer →".
- `js/59-puls.js` rad 43–50: projektets "Just nu" visar läget och länken "Öppna beslutskön →", aldrig själva frågan.
- `js/49-portfolj.js` rad 251: "Väntar på dig" i portföljen är en punktlista med länken "Öppna Arbetsrum →".
- `js/62-omradesflikar.js` rad 38–41: rutan "Behöver dig i …" finns på alla tio flikar och är oftast en tom förklaring (bild 33).

**2. Läge utan orsak och utan ägare.**
Bild 34: åtta projekt, alla med etiketten STÅR STILL i samma orange färg. Orsaken finns i datat men ritas inte i listan.
- `js/49-portfolj.js` rad 206–216 (`pfProjRad`): raden får bara namn, etikett och budgetstapel. Orsaken (`r.orsak`) ritas bara i `pulsKort`, `js/59-puls.js` rad 38.
- Samma etikett täcker fem olika lägen: väntar på ägaren, väntar ett dygn, planeras om, tekniskt fel hos en assistent, provprojekt som vilar. Ingenstans står vem som har nästa steg.
- När allt har varningsfärg betyder färgen ingenting.

**3. Assistenternas arbetsdata ligger i ägarens vy.**
- Bild 33, fliken Roadmap och byggare: `js/62-omradesflikar.js` rad 83–113 (`ofByggareKort`) skriver ut reservationernas fritext (`u.vad`, `u.lage`) oavkortad: filnamn, PR-nummer, migrationsnummer. Fyra spalter text utan en enda åtgärd för ägaren.
- "Steg och fasgrind", `js/53-fasgrind.js` rad 81–112: kolumnen KÄLLA visar databasens tabellnamn (`zeus_byggorder`). Fyra knappar (Nytt initiativ, Ny milstolpe, Nytt efterfrågebevis, Nytt krav i grinden) för sådant ägaren inte har bett om. "Steget är höjt" står på två ställen. "Steg 1 kräver ett initiativ" visas fast steget redan är 2. Frågan "vad ska jag göra nu?" besvaras inte.
- Bild 38, projektets Under huven (`js/59b-projekt-underhuven.js`): repo och Vercel-id, intern referensadress, "Kravversion: 0", mallversion och läsdjup, commit-sha, en misslyckad återställning.

**4. Projektet har tio flikar, och historiken visar varje försök i stället för läget nu.**
- `js/10-rutter.js` rad 17–26: Portfölj, Idéer, Kunder, Byggkarta, Arbetsrum, Styrning, Roadmap och audit, Agent, Under huven, Drift. Alla ligger i samma nivå.
- Bild 37: fliken Agent innehåller bara platshållaren "Byggs i skiva 8" (`ritaVy`, `js/10-rutter.js` rad 82–89). Tomma flikar visas som om de hade innehåll.
- Samma "Just nu"-ruta ritas överst på varje flik (`pulsYtaRita`, `js/59-puls.js` rad 60), så flikarna ser likadana ut.
- Bild 36, "Tidslinje · 99 steg" (`js/53b-tidslinje.js` rad 289–291): en rad per försök. "Projektet har inget nästa steg" upprepas 16–19 november och "Baslinjerapport saknas" fem gånger, med etiketterna VERKSTÄLLD, MISSLYCKAD och INAKTUELL och en knapp per rad. Det ägaren vill veta ryms i en mening: baslinjen behövde fyra försök och är godkänd.

**5. För många ingångar i samma nivå, och två olika mått på hur långt ett projekt har kommit.**
- `js/10-rutter.js` rad 5–34: 29 rutter. `js/62-omradesflikar.js` rad 8–19: tio områdesflikar ovanpå sidomenyn. Zeus, Vakter, Drift, Växeln och Idéer har samma vikt.
- Stationerna (idé, baslinje, byggplan, bygg, mål; `js/49-portfolj.js` rad 204) och fasgrindens steg (Idé, Validering, Bygge, Lansering, Intäkt, Skala; rad 201) är två skalor för samma sak. Ett projekt kan vara "steg 2" och "station 4" samtidigt.

**6. Sidan säger vad den inte vet, inte vad som gäller.**
"okänt", "saknar källa", "Station okänd" och långa förbehåll står i brödtexten (`js/62-omradesflikar.js` rad 21, 111, 141–148; `js/49-portfolj.js` rad 209, 250). Det är rätt att aldrig visa okänt som noll, men förbehållen tar plats från beskedet. Tillsammans med problem 2 ger det intrycket att allt står still, också när Zeus arbetar.

## Vad mockupen gör åt det

| Problem | I mockupen |
|---|---|
| 1 | Ett ställe för beslut, överst. Frågan, vad ja och nej betyder och knapparna står på kortet. Samma kort visas i projektets "Just nu". |
| 2 | En rad per projekt: var i kedjan, en mening om varför, vem som har nästa steg. Fyra lägen, färg bara för tre av dem. |
| 3 | Byggare, PR:er, vakter, drift, Växeln och ekonomi ligger under "Under huven". Fasgrinden är en rad och en mening, resten bakom "Visa detaljer". |
| 4 | Projektsidan är en vy: Just nu, kedjan, tre händelser där upprepningar är hopslagna. En länk: "Under huven (för felsökning)". Tomma flikar visas inte. |
| 5 | Två val i menyn: Översikt och Under huven. Kedjan är bilden av läget. |
| 6 | Rubriken säger läget i klartext ("3 beslut väntar på dig" eller "Inget väntar på dig"). |

Zeus-vyn (bild 35) är oförändrad och ligger som tredje del av översikten.

## Öppen fråga till ägaren

Fasgrinden och kedjan räknar olika. Mockupen visar kedjan som bild och fasgrinden som textrad ("Fasgrind: steg 2 av 6 · Bygge"). På sikt bör det vara en skala.

## Förhållande till ärende #1110

Uppdraget hos Cursor (beslutet med knappar i "Just nu", orsak och vem i projektlistan, en rad per uppdrag) täcker delar av problem 1, 2 och 3. Mockupen går längre i tre saker som inte ligger i #1110: en gemensam ägarvy med tre frågor, tio projektflikar som blir en vy, och hopslagen historik.
