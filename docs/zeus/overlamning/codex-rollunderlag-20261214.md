# Bind källunderlag och beviskrav till rätt projekt i textläget

Codex ansvarar med Claude som reserv. Gren codex/rollunderlag-20261214, byggd på 2ca78679. Exakt version anges i PR.

Avgränsning och berörda filer står i uppdragsraden. Nästa steg är oberoende granskning, ordinarie kontroller och ny kontroll mot aktuell main före integration. Behåll utkastet utan egen merge. Inga aktiveringar, betalningsprov eller driftbeslut. Återställ genom att lämna grenen utanför integration. En driftsatt migration kräver eget återställningsbeslut.

14 december 2026, Codex.

19 december: grenen sammanfogad med main f4f76995 utan konflikt. De fem riktade proven i cloud.test_kommersiellt_underlag är gröna. Datumstyrda källor förnyas inte automatiskt och upphör att ingå efter sin giltighetstid. Inga externa anrop, kundkontakter eller aktiveringar har gjorts. Fristående granskning på den publicerade slutversionen och obligatorisk CI återstår; Claude mergar som granskare.
