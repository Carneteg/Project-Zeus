# Gittransport för publiceraren

Status: komponent för oberoende granskning. Inte kopplad till drift. SPLIT_BUILD_READY förblir false.

cloud/git_remote.py implementerar head/push-portarna i publish_flow med Git som separat process. Endast de två fasta repoadresserna i kontraktet och exakt validerad preview-ref accepteras. Commit och bascommit binds vid konstruktion. Lokal import av betrodd bas och validerat bundle sker utan nätbehörighet eller token. Ancestry kontrolleras före push.

Token används endast i miljön för nätprocessen och dess tillfälliga askpass; aldrig i URL, Git-konfiguration eller felmeddelanden. Hooks, credential helpers, redirects, ersättningsobjekt och ärvd global/systemkonfiguration är avstängda. Svar och körtid är begränsade.

## Atomär skapa-enbart-semantik

En vanlig push kan fast-forwarda en ref som skapats av en annan körning efter föregående läsning. Transporten använder därför exakt --force-with-lease=refs/heads/<förväntad-ref>: med TOM förväntad gammal ref. Det är en atomär kontroll att refen inte finns. En redan existerande ref kan aldrig skrivas över, inte ens genom fast-forward. Varken --force eller +refspec används.

Detta preciserar tidigare formulering om att aldrig forcera: inga befintliga refs får ändras. Flaggnamnet innehåller force, men den tomma leasen kräver frånvaro och tillåter enbart skapande. Oberoende granskning av just denna kontraktstolkning krävs före aktivering.

En misslyckad eller avbruten push kan ha hunnit genomföras. Resultatet är då unknown och publish_flow måste läsa auktoritativ remote-head innan kvittens eller nytt försök.

## Verifiering och återstående arbete

Åtta tester använder riktiga lokala Git-repon och bundle-filer: exakt ref, konkurrerande befintlig ref, förlorad pushkvittens, fel mål/commit, symlänk, saknad bas, konfigurationsinjektion och felaktigt head-svar. Inga externa refs eller riktiga tokens används.

Detta är ännu inte det kompletta isolerade byggflödet. Betrodd databasidentitet, workflow-koppling och sammansatt slutverifiering återstår. PR:en ändrar ingen runtimeflagga, budget eller installerad migration.
