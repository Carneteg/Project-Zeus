# Repoanalys för Zeus — 2026-10-27

## Omfattning och metod

Åtta uppladdade ZIP-filer granskades som opålitlig källdata. De två
`andrej-karpathy-skills-main`-arkiven är byteidentiska
(`384f310b37e89242dc00c4b58e1d84abf6454eeb3d24c0f9412c56e251573cd7`),
så underlaget innehåller sju unika repoögonblick.

Ingen kod från arkiven kördes, installerades, importerades eller vendorerades.
Analysen är bunden till arkivens SHA-256 och utvalda filers fingeravtryck i
`third_party/references/registry.json`. Arkiven saknar verifierad full upstream-
commit, så inga poster får högre status än `evaluate` eller `watch` och ingen
integration påstås.

## Beslut per konkret behov

### 1. Betrodd Kain-runtime och kontrollplan

| Kandidat | Värde för Zeus | Beslut | Ska inte tas |
|---|---|---|---|
| ever-works | Negativa prov för förgiftade Git-filter och omdirigerad `.git`; budgetgränser som explicit kontrakt | **Evaluate först** | Hela plattformen, Temporal-stacken, auth eller AGPL-kod |
| last30days-skill | Bunden subprocess-timeout, processgruppsstopp, output-dränering och låst atomisk cachepublicering | **Evaluate först** | Researchmotorn, cookie-/browseråtkomst, leverantörsnycklar eller credits |
| agent-tincan | Hashkedjad revisionslogg, identitetsbunden avsändare, hopplimit och minimerade wake-payloads | **Evaluate först** | Tailscale-relay, självuuppgradering, webbgateway eller en ny parallell kontrollplan |

Genomförandeordningen är entydig: först den centrala, atomiska
replayledgern och consume/complete-transaktionen; därefter en separat isolerad
Kain-launcher med negativa prov för förgiftad Git-konfiguration, omdirigerad
`.git`, unika worktrees och oföränderlig Git-metadata. Båda behövs före
pollerintegration. Last30days processgrupp är endast referens: Kains hotmodell
kräver cgroup/PID-domän, eftersom ett fientligt barn kan skapa en ny session och
lämna en vanlig processgrupp. Tincans hashkedja kan komplettera den centrala
ledgern för manipulationsdetektering, men får inte ersätta transaktionell
replaykontroll eller databasbehörighet.

### 2. Modellväxel, providerbevis och användningsmätning

| Kandidat | Värde för Zeus | Beslut | Ska inte tas |
|---|---|---|---|
| openbot | Leverantörskonformitet för list/start/avbrott/återupptagning och normalisering av kumulativa kontra per-anrop-tokenräknare | **Watch / clean-room** | Kodkopiering eller kommersiell distribution; PolyForm Noncommercial passar inte Zeus intäktsmål |
| ever-works | Tester för valutaavgränsad budget, nolltak och ägar-/plugin-scope | **Evaluate som testidé** | App-logik som budgetauktoritet; Zeus budget ska fortsatt ligga i databastriggers |
| ECC | Change-impact-matris med kod, data, kontrakt, test, release och rollback | **Watch** | Ett nytt agent-OS, fler parallella dokumenthierarkier eller generiska hooks |

OpenBots provider-konformitetsmatris är en bra kravbild för Växeln, särskilt
avbrott följt av ny körning, återupptagning och saknad session. Licensen gör
koden olämplig att kopiera till ett system med kommersiella projekt. Om mönstret
används ska testerna därför utformas självständigt från Zeus kontrakt och
verifieras mot en exakt, tillåten källa.

### 3. Projektisolering, UI och arbetsdisciplin

| Kandidat | Värde för Zeus | Beslut | Ska inte tas |
|---|---|---|---|
| ever-teams | Serverägd projektavgränsning och arkitekturtest för tydligt metadataägarskap | **Watch** | Hela PM/ERP-stacken, Gauzy-beroenden eller AGPL-kod |
| andrej-karpathy-skills | Små, kirurgiska diffar och verifierbara framgångskriterier | **Watch** | Ny separat skill; Zeus regler täcker redan nästan allt och arkivet saknar full licenstext |
| ECC | Domänspråk skilt från beslut, plus efterkontroll av planerad mot faktisk diff | **Watch** | Dubblering av `ZEUS-UPPDRAG`, `SAMARBETE`, `OVERLAMNING` eller befintliga reviewgrindar |

Ever Teams bekräftar Zeus befintliga val att isolera projekt med serverkontroller
och att hålla visningsmetadata hos en tydlig ägare. Det finns inget skäl att
importera dess UI eller datamodell före go-live. Karpathy- och ECC-materialet
validerar befintliga arbetssätt men ger låg nytta jämfört med ännu en lokal
skillinstallation.

## Prioriterad nyttolista

1. **Kain PR A:** central replayledger och atomisk consume/complete med
   hashkedjat revisionsbevis som extra detektionslager.
2. **Kain PR B:** isolerad launcher med unikt worktree, verifierad `.git`-
   pekare, neutraliserad Git-konfiguration, read-only Git-metadata och
   cgroup-baserad full processavslutning.
3. **Växel:** provider-konformitetstest för start, avbrott, återupptagning,
   saknad session och tokenräknarnas semantik.
4. **Senare UI-förfining:** behåll Zeus egen projektvy; återanvänd endast
   mönstret serverägd projektavgränsning om en konkret UI-regression kräver det.

## Säkerhets- och licensgränser

- OpenBot är PolyForm Noncommercial och får endast vara studiereferens för Zeus
  kommersiella mål.
- Ever Teams och Ever Works är AGPL-3.0; ingen kod tas in utan separat
  licensbeslut och attribution. Nuvarande rekommendation är mönster/testidéer,
  inte kod.
- Last30days får inte tillgång till browsercookies, X-sessioner, externa
  providercredentials eller betalda credits genom denna analys.
- Ingen kandidat får bli en parallell budget-, arbetsflödes-, identitets- eller
  sanningskälla. Supabase och Zeus kontrakt förblir auktoritativa.
- OpenClaw återinförs inte genom någon av källorna.

## Kostnad och drift

Extern Zeus-providerkostnad: **0 kr**. Ingen SQL, Edge Function, hostinstallation,
tjänstestart, secret, routing eller modellkörning ingår. Planeringsintervallen i
registret är osäkra uppskattningar, inte uppmätt besparing.
