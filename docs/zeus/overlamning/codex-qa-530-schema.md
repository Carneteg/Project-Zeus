# QA efter omförsök, schema för 530

- Ägare och reserv är Codex och Claude. Bas ca52b4e0, reservation 2b4eedc8, gren codex/qa-530-schema.
- Kontroll 341 kunde inte läsa schemat med två timmar. De två nya schemana ger 1 440 minuter vardera. Funktionen som avgör om QA får kvitteras är oförändrad.
- Läsprov av scheman och simulerade jobbrader samt lokala filkontroller genomförda. X7 prövar scheman, avvikande jobb, återställning och ominstallation med stubb. X7 återstår.
- Efter fristående granskning och samordnad provtur enligt #1243 krävs nytt versionsbundet driftbeslut. Återanvänd aldrig de gamla summorna i #1895.
- Uppdaterat av Codex den 31 december 2026. Godkända byggorder på första försöket var 83 av 129 med forsok=0.
- Efter granskning av d477ac7c tillåter återställningen redan borttagna jobb och funktioner. Andra funktionsversioner, dubbletter och okända jobb ger stopp. Ny summa för återställningen. X7 prövar även noll jobb, ett jobb och upprepad återställning.
