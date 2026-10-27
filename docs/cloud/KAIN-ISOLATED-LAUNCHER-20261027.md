# Kain paket B — isolerad launcher (kandidat)

Status: **offlinekandidat, inte integrerad eller aktiverad**.

Bas: paket A head `9e16eacf34004789c6e7a2db3381beb8f86e7225`.
Skrivägare: Codex/root. Omfattning: ny launcher, dess tester och denna
rapport. Ingen extern repokod är kopierad; implementationen är clean-room från
acceptansen i issue #258.

## Nytta för Zeus

Launchern gör verifierarens sju runtimepåståenden möjliga att härleda från en
separat värdgräns i stället för att lita på modellen:

1. en ny isolerad Git-common-dir och worktree per körning;
2. rå blobmaterialisering utan checkoutfilter, textconv eller hooks;
3. modellens skrivyta begränsad till exakt förskapade allowlistfiler;
4. hela modellens cgroup avslutas med TERM, KILL och väntan till tom domän;
5. worktree och Git-metadata fryses read-only före verifiering;
6. verifieraren körs i en separat bubblewrap-sandbox utan nät och med ren miljö;
7. stdout/stderr går till en kontrollägd, storleksbegränsad temporär fil utanför
   modellens skrivyta och sparas bara som hash/storlek.

Det finns ingen svag fallback. Saknad bubblewrap, delegerad cgroup v2,
hashpinnad exekverare, säker Git-bas eller full processrensning ger
`IsolationBlocked`.

## Säkerhetsgränser

- Källrepot måste vara en absolut vanlig katalog med en lokal vanlig
  `.git/`; symlinkade källor och länkade worktrees nekas.
- System/global Git-konfiguration ersätts med tom konfiguration. Lokal
  include/includeIf, filter, diff/textconv, hooksPath, fsmonitor,
  credential/url-omskrivning och andra exekverbara omdirigeringar nekas innan
  objekt hämtas.
- Objekt flyttas via lokal Git-protokoll till en ny bare common-dir med fsck.
  Bara vanliga blobbar i mode 100644/100755 materialiseras. Tracked symlinks,
  gitlinks, case-kollisioner och farliga `.gitattributes` stoppas.
- Modellen ser worktreet read-only, en tom fil över `.git` och RW-bind endast
  för allowlistens exakta vanliga filer. Loader-/Git-injekterande miljöfält
  nekas; eventuella providersecrets ligger bara i modellfasens environment och
  aldrig i argv eller verifierarfasen.
- Verifieraren ser hela körkatalogen read-only, har `--unshare-net`,
  `--clearenv` och inga modellsecrets.
- Processkontrollen bygger inte på processgrupp. Alla fork/setsid/double-fork
  ärver kernelns cgroup; kvarvarande medlem efter TERM→KILL→wait blockerar
  terminalt.

## Offlineprov

Kommando:

```sh
python3 -m unittest cloud.kain.test_isolated_launcher -v
python3 -m py_compile cloud/kain/isolated_launcher.py cloud/kain/test_isolated_launcher.py
```

Resultat: 16/16 gröna och compile grön.

Negativa fall omfattar lokal Git-include, filter, textconv, hooksPath,
filter/diff/working-tree-encoding i attributes, omdirigerad `.git`, symlinkad
källrot, separat worktree-konfiguration, städning efter avvisad preparation,
tracked symlink, hardlink/symlink efter modellfas, loader-injekterande miljö,
fel exekverar-/assethash, timeout, outputgräns, pidfd-identitet,
TERM→cgroup.kill och kvarvarande process.

## Vad proven inte bevisar

Den här Codex-miljön har `/usr/bin/bwrap`, men kernelmiljön nekar bubblewraps
nätverksnamespace och `/sys/fs/cgroup` är inte skrivbart/delegerat. Därför är
det verkliga bubblewrap+cgroup-provet **inte kört här**. Cgroupalgoritmen och
sandbox-argv är testade deterministiskt, men det är inte samma sak som ett
värdbevis mot Kains systemd-user-slice.

Kandidaten är inte ansluten till `host_runner.py`, `delivery_verifier.py` eller
`poller.py`. Den skapar inget replaykvitto och kan inte ge `completed`.

## Kvar före integration

1. En oberoende reviewer granskar exakt PR-head och full obligatorisk CI är
   grön.
2. På Kain-värden delegeras en snäv cgroup-v2-subtree och den installerade
   bubblewrap-versionen verifieras utan att bredda hem-, policy- eller
   credentialytor.
3. Ett nätverksfritt hostprov kör verklig ny session/double-fork,
   SIGTERM-resistent barn, timeout, outputtak och residualkontroll.
4. En separat integrations-PR binder launcherresultatet till
   `delivery_verifier.py` och paket A:s replayledger. Den PR:n måste bevisa att
   kontrollkanalen ligger utanför modellens skrivdomän och att verifierarens
   hash/profil exakt matchar replaytokenen.
5. Först därefter kan en separat budgetreserverad modellpilot övervägas.

Ingen merge till main, hostinstallation, tjänstestart, modelltrafik,
Supabase-skrivning, budgetändring eller produktion ingår i paket B.
