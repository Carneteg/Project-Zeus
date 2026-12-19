# Prova ett rollbundet metodkort i taget och följ upp utfall lokalt

Codex ansvarar med Claude som reserv. Gren codex/metodprov-20261214, byggd på 6e3055d5. Exakt version anges i PR.

Avgränsning och berörda filer står i uppdragsraden. Nästa steg är oberoende granskning, ordinarie kontroller och ny kontroll mot aktuell main före integration. Behåll utkastet utan egen merge. Inga aktiveringar, betalningsprov eller driftbeslut. Återställ genom att lämna grenen utanför integration. En driftsatt migration kräver eget återställningsbeslut.

14 december 2026, Codex.

19 december: main f4f76995 inlagd utan konflikt. Okänt metodkort ger ValueError i överlämning och rapport, beroenden jämförs utan ordningskrav och saknade beroenden nekas. Åtta riktade prov gröna. Endast lokalt underlag, ingen aktivering. Fristående granskning och obligatorisk CI återstår; Claude mergar som granskare.
