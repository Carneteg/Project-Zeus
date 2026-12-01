# G0 från mandat till baslinjebeslut

Det positiva projektet från [mandatprovet](https://github.com/Carneteg/Project-Zeus/pull/1220) fortsätter i samma kastbara PostgreSQL 16-databas. Indatans enda mening beställer både vattenstånd och badtemperatur. Ordinarie underlagssvep ska ta fram de tre låsta produktkraven ur den godkända idén. Workern tar analysuppdraget genom sin ordinarie riktade kö. Ett avsiktligt felcitat ska ge ett nytt uppdrag med avslagets orsak och lämna beslutskön fri från en begäran om teknisk komplettering. Ett andra modellsvar med tre ordagranna citat ska spara baslinjerapporten och lägga fram en Proceed/Adjust-fråga för samma projekt.

Modelltexterna, den föregående ägarattesten och den externa miljön är syntetiska. Testet observerar databasens egen kö, mandat, underlag, citatprövning och beslutsrad. En besvarad affärsfråga, läst produktrepo, produktion och ett slutligt leveranskvitto kräver separata bevis.

Den ordinarie körningen är `bash scripts/g0_mandat.sh` i Kontrakts databasdel slut-1. Testet stänger av dispatch, kräver provets lokala markerade databas och använder den nätverksisolerade PostgreSQL-behållaren. Köraren avvecklar klonen efter provet.
