# Kain utan OpenClaw — avgränsad kandidat

## Beslut och nuläge

OpenClaw ska tas bort ur Kains körväg. Den nuvarande tjänsten förblir
`disabled` och `inactive` medan ersättningen bevisas. Den här etappen ändrar
inte pollern, systemd, Supabase, routing, hemligheter eller installationen och
gör inga leverantörsanrop.

Zeus har redan en budgetstyrd Kimi-väg: Edge Functionen `vaxel` kan routa
`koda-liten` och `koda-stor` till Moonshot och översätter kontraktets
verktygsblock till OpenAI-kompatibla `tool_calls`. Ersättningen ska använda
den vägen. Moonshot-nyckeln stannar i Supabase Vault; värden får endast en
separat namngiven `sb_secret_`-nyckel till Växeln, aldrig `service_role` och
aldrig Moonshots nyckel.

## Kandidatens säkerhetsgräns

`cloud/kain/vaxel_runner.py` är en frikopplad prototyp. Den:

- binder uppdraget till jobb, fence, attempt, payload-hash, base commit och
  base tree innan nätverk;
- kräver en ren absolut Git-arbetskopia på exakt bas;
- fäster Växelns URL till projektets exakta Supabase-origin och skickar bara
  en `sb_secret_`-nyckel i `apikey`-headern; HTTP-redirects nekas innan en ny
  request kan bära nyckeln till en annan origin;
- gör exakt ett HTTP-försök per runda och hittar aldrig på kostnad efter
  osäkert transportutfall;
- kräver att svaret faktiskt anger den förväntade Moonshot/Kimi-routen;
- exponerar bara `read_file`, `write_file` och `delete_file` för exakt angivna
  sökvägar; ingen shell, process, Git, nätverksklient eller paketinstallation;
- nekar traversal, `.git`, credentialsökvägar, symlänkar, hårdlänkar,
  okända fält, dubbla tool-call-id:n och skrivkonflikter i parallella anrop;
- tillåter högst en muterande operation per parallell batch och löser alla
  reads/preconditions före den mutationen;
- summerar endast Växelns rapporterade tokens och kostnad;
- returnerar `candidate_unverified`. Modelltext kan aldrig ge `completed`.

Den separata verifieraren i draft-PR #251 är fortfarande leveransgrinden.
Prototypen anropar den inte, eftersom verifiering i drift först kräver en
kontrollägd kvittokanal/replayledger samt bevisad nätverks- och
subprocessisolering för de betrodda testerna.

## Återstående blockerare före drift

1. En granskad modellåsning eller routingregel måste garantera Kimi före
   anropet. Att upptäcka fel provider först i svaret är fail-closed för
   filändringar men kan redan ha kostat pengar.
2. Växelns deploy måste vara versionsbunden till den granskade main-koden och
   aktuell availability-policy; den observerade produktionen ligger efter
   repo-main.
3. En kontrollägd kanal och beständig replayledger måste binda kandidat,
   Växel-kvitton och verifierarkvitto till samma job/fence/attempt.
4. Launchern måste hålla en bevisad exklusiv worktree-lease under modellfasen;
   inga andra processer får kunna byta fil eller katalog mellan kontroll och
   operation. Filverktygens pathkontroller är inte en OS-låsning.
5. Betrodda tester ska köras efter modellsteget i en nätverksfri sandbox med
   read-only `.git`, utan secrets och utan modellskrivbar kontrollstate.
6. Runtimeintegrationen måste granskas mot #244 innan någon pollerfil övertas.
7. Först därefter får en liten, budgetreserverad livekörning göras. Faktisk
   kostnad och terminal Växel-loggrad ska kontrolleras innan aktivering.
8. OpenClaw säkerhetskopieras och avinstalleras sist, efter verifierad
   ersättningsdrift och med tjänsten fortsatt stoppad under bytet.

## Testomfång i denna etapp

Offlineproven använder en skriptad transport och skickar inget nätverk. De
täcker den lyckade verktygsloopen, frånvaro av shell/Authorization-header,
exakta sökvägsgränser, secretblockering, traversal/`.git`/symlänkar,
atomiskt nekade skrivkonflikter, okända verktyg och kommandofält,
provider-/modelldrift, kostnadstak före mutation, dirty/wrong-base,
payloadtampering, pinnad URL/nyckel/timeout, HTTP-fel utan retry, malformerat
svar, nekad redirect, service-role-JWT, partiell batchmutation, dubbla
tool-call-id:n och delete-/parentgränser.
