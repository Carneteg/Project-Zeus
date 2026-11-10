# Produktionsorder för #699 och #701

Ägaren Tobias gav i aktuell Codex-chatt ordern **”gör merge och
produktionsinstallation”**, direkt efter slutkvittot för #701/14a374ba:
fyra gröna kodjobb och faktisk Supabase-provning av självtest-/återställningskedjan.
Detta är ett verkligt nytt merge-/driftmandat, inte ett påhittat svar i databasen.
Ingen JWT, svar/svar_av eller retroaktiv JA-post konstrueras.

## Avgränsning

Ordinarie integration av #699/1de28ba, #701/14a374ba och aktuell main
9861aad (#702 och #704),
med båda historierna bevarade och ny kombinerad CI. Fyra runtime-SQL-filer
278–281 behålls byteexakt. `DRIFT_JA.json` bär datum, ordagrant citat,
avgränsning och SQL SHA256 per migration. Den befintliga listans negativa
testassertion uppdateras med exakt dessa fyra verkligt godkända nummer;
negativproven för olistade 131/222 förblir oförändrade. STATUS anger explicit
ordningen 278→279→280→281 men inget nummer flyttas till i_drift före kvitto.
277 är inte ett artificiellt beroende och 282 tillhör sin andra skrivägare.

Under första integrations-CI hade main hunnit få #704:s säkra
leverantörsdiagnostik. Actions provade ett faktiskt merge-träd med den nya
huvudkoden, där HTTP-diagnostikens äldre attrapp inte kände till #699:s
urvalsjournal, färska rollbevis och bundna nyckelläsare. Alla tre positiva
HTTP-fall avbröts med `unexpected database call: agent_events`.
Main9861aad har därför tagits in normalt med diagnostikrättningen bevarad.
Endast dess testfixture anpassas till verklig nyckel-/bevis-/journalkoppling;
ingen runtimegrind ändras för att dölja felet.

Lokalt kördes det oförändrade verkliga HTTP-handlarflödet i Node24 med en liten
Deno env/serve/test-attrapp: 3 fail/1 pass före rättningen, 7/7 pass efter.
De tre nya negativa fallen nekar saknat bevis, roterad nyckel och nekad journal
med noll nyckelläsningar, reservationer och leverantörsanrop. Originalproven
för research, obehörig anropare, säker diagnostik, exakt ett försök och en
slutavräkning består. Detta är inte full native-Deno; den krävs i ny head-CI.

Merge av #699 kan publicera befintlig Cockpit automatiskt från main och nya
workerjobb använder main. Detta ingår i ägarens publiceringsorder. Ny separat
Edge som kräver279:s bundna nyckel-RPC får inte publiceras innan DB är verifierad.
Ingen betald modellprovning/M6, höjning av budget, ny nyckel eller installation
av återställningsfiler ingår. #652:s revisionsavvikelse förblir öppen.

## Avstämning och säker ordning

Produktionsläsning 10 november 06:42:31.689159 svensk tid: 0 aktiva tasks,
0 begärda/startade körningar, 0 aktiva byggorder; en worker aktiverad.
5000 kr totalt, 4 globalt, 2 per projekt, moln/växel/bygge på och nödstopp av.
Den aktuella 39-namnsinventeringen (29 befintliga funktioner, 10 frånvarande,
två nya index frånvarande) är exakt samma fullständiga definitioner/ägare/ACL
som den provade produktionsbaslinjen. Snapshoten är en observation, inte ett
produktionslås: den och aktiva jobb måste avstämmas igen före verkställighet.

1. Slutläs kombinerad exakt-head-CI, blockerande fynd och riskunderlag; normal
   merge av integrationsheaden med förväntad SHA. Ingen bypass av skyddad main.
2. Verifiera faktisk main/worker-källversion, återställningspaket och aktuella
   worker/Edge/UI-versioner. Pausa NYA jobb genom befintlig behörig väg och
   verifiera dränering direkt före installation; nödstoppet får inte kringgås.
3. Starta endast befintligt `zeus-drift-godkand.yml` på godkänd main med indata
   `migration=278,279,280,281`, `kvitto_igen` tomt. Ingen dubbel apply av något
   redan verifierat installerat nummer. Första fel/okända utfall stoppar kedjan.
4. Befintligt workflow kör förberedelse, transaktionsvaktad rollback-torrkörning,
   riktig apply, lagrad SQL/hash/version, N/N, DDL-logg och advisors. Ägarköns
   faktiska status återges; chatgodkännandet i DRIFT_JA får inte förvandlas till
   ett fabricerat is_admin-svar eller ett falskt kvitto i kön.
5. Efter verifierad DB: separat godkänd Edge-publicering, faktisk versionsparitet
   och UI-åtkomst/negativfall; därefter säkert återupptagande. Saknade färska
   rollkvitton innebär fortsatt stopp för berörda modelluppdrag. M6 är separat.

## Faktiskt åtkomsthinder

Den anslutna GitHub-API-appen kan läsa och merga men saknar workflow-startverktyg.
Befintlig `gh api` gav Forbidden; `gh auth status` kan inte verifiera dess token.
Miljöns färska policy är enforced/restricted och har **inte api.github.com** i
allowlist. Inga konfigurerade hemligheter eller utgående identiteter finns i
den aktuella miljökonfigurationen. Extra nätåtkomst på kommandot ändrade inte
utfallet. Inget tokenvärde lästes eller exponerades.

`zeus_workflow_dispatch` har en faktisk tillåtelselista som utesluter
driftworkflowet. Den får inte utökas eller kringgås med ad hoc Vault-läsning,
direkt HTTP från SQL, ny push-trigger eller direkt produktions-DDL för att
slippa den blockerade starten. Lokalt browser-/desktopstyrverktyg saknas;
deklarerat remote_desktop=enabled/state=unknown bevisar inte en användbar session.

När integrationspaketet är färdigt återstår en legitim start från GitHub Actions
eller en godkänd miljökonfiguration med tillåten API-host och befintlig behörig
identitet. Ingen nyckel ska lämnas i chatten. Detta är ett åtkomsthinder, inte
saknat ägargodkännande och inte en begäran om ett nytt godkännande av samma arbete.

## Risk och bevisgräns

Kritisk/BK-C; intern Codex-verifiering. Källor och faktiska PG-/Supabaseprov finns
i `699-SJALVTEST-ATERSTALLNING-2026-11-10.md` och #701:s slutkvitto.
Normal mainintegration ändrar inte dessa SQL-/testblobbar. Kombinerad CI ska
slutläsas på den nya headen. Produktionsinstallation och runtime-versionsparitet
är **inte utförda** genom detta dokument. Uppdatera verkliga kvitton efteråt,
inte i förväg. Ingen automatisk kvalitetsflagga eller oberoende AI-ACK skapas.
