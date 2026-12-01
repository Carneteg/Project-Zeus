# Kundprov i ägarvyn

PR #1254 bygger på #1251 och tar hand om ägarens läsväg i #1249. Grenen är `codex/agarvy-kundpanel-1249`. De två Chromium-körningarna och källrapporten från #1250 finns arkiverade på `7541d309f9d1529a938936ea50b7808239a75f74`. Arkivet är oberoende av Actions tidsbegränsade lagring. Den svenska sammanställningen återger de sju provuppgifterna och länkar till bilderna, de bägge körprotokollen och den versionsbundna kravkopplingen.

Ett öppnat projekt måste matcha både ID och slug i den ägarbehöriga läsningen. Teamet Customer Intelligence visar det historiska syntetiska provet separat från teamets aktuella status, kopplad rollhändelse och effekt för verkliga kunder. Provets registrerade omprovstid visas även efter att artefakten har löpt ut. Nya prov kräver en dokumenterad källa. En automatisk mottagning och kopplingen till framtida rollhändelser hör till projektets rapport- och rolloggsarbete.

Den ordinarie vägen via projekt, team, källor och mandat provas i `tests/test_resa_agarvy.py`. Ett annat projekt med samma namn och slug och en avvikande slug med rätt ID prövades också. Frontendbygget och samtliga sju Chromium-prov av ägarvyn och Company map är gröna lokalt. Nästa steg är granskning och CI på slutlig head.
