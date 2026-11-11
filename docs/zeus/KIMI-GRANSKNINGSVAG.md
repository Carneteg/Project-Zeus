# Kimi: avgränsad startväg för oberoende PR-granskning

Veckopunkt6, direktuppdrag9nov2026: bygg vägen och verifiera den därefter.
**Byggd kandidat, inte aktiverad eller verifierad i drift.** Codex bygger;
Kimi är utsedd oberoende granskare enligt #143/6733164144. Inget själv-ACK.

## Beteende

Det manuella workflowet `zeus-kimi-review.yml` läser bara
Carneteg/Project-Zeus. Operatören anger PR-nummer, exakt head, reservationsgräns
och om ett betalt försök faktiskt ska göras. Standardläget ger bara offert.
Inga scheman eller stående agenter skapas och Zeus cell förblir pausad.

Workflowet kör bara main-kod. Det checkar aldrig ut PR-kod, installerar inga
PR-beroenden och exekverar inga PR-tester, verktyg eller migrationsfiler.
GitHub-token har läsrätt; inga DB-, leverantörs- eller App-nycklar finns i jobbet.

Fullständiga före-/efterversioner hämtas via Git-träd och blobbar på fasta SHA.
Blobhash, byteantal och UTF8 verifieras. Filantal måste matcha PR-metadata;
trunkerade träd, saknade filer, binärer, submoduler, symlänkar och för stora
underlag stoppas. Ingen tyst förkortning. PR-diskussion och samtliga tillgängliga
checks/statuses följer med som bevis, aldrig som instruktioner.

## Identitet och växel

Den nya OIDC-ingången `pr-granskare` anropar en separat modul i växeln,
`vaxel/pr_review.ts`. Den återanvänder växelns styrkontrakt, Moonshot-adapter,
fasta leverantörsadress, pris-/cacheberäkning, Vault-RPC och befintliga
reservations-/avräkningstriggers i `zeus_vaxel_log`. Ingen direkt modellnyckel
lämnar servern till CI, användaren eller granskningsprompten.

Modulen är låst till arbetsytan zeus, klass granska och moonshot/kimi-k3.
Den ändrar varken gemensam routning, modellås eller andra pågående växeländringar.
Den vanliga granska-listan innehöll inte Kimi vid kontrollen. Därför räcker
det inte att bara ge en ny klient serveråtkomst till det generella API:t.

JWT måste vara signerat RS256 av GitHub, högst fem minuter gammalt och binda
exakt repo-/ägar-ID, main-gren, manuellt event, Carneteg som aktör, första
körningsförsöket, skyddade miljön zeus-readback och just det nya workflowet.
Audiencen är `zeus-kimi-review:zxxxmxrhvhxpvgqebqhb`. Den gamla
zeus-readback-identiteten/audiencen nekas. Inga ägarclaims konstrueras i SQL.
Det befintliga läskvittots verifierare eller RPC får inga nya rättigheter.

Detta är inte #645:s signerade mergegrind. Skydd mot alla mergevägar eller
verifierad credentialseparation påstås inte. Ett utlåtande ger aldrig automatisk
merge-/drifträtt; gamla C-listan gäller.

## Kostnad och kvitto

En offert binder hela underlagets SHA256, repo, PR, bas/head, modell,
styrkontrakt och den avlästa prissnapshoten. Pris måste finnas, vara giltigt
och högst30dagar gammalt. Osäker/tvingande tillgänglighetspolicy nekas;
en aktiv enforce-policy måste ha egen granskad provintegration först.
Offertläget gör inget modellanrop, tar ingen reservation och läser ingen hemlighet.

Betalt läge godtar exakt samma offert. Servern reserverar först genom de
befintliga DB-grindarna. Månadstak, nödstopp, workspace-/modellbudget och
befintliga lås gäller fortfarande. Taket för denna nya väg är högst50kr per
försök inom befintliga ramar; inget månads-/projekttak höjs. Den stora övre
reservationen beror på konservativ UTF8-byteberäkning och hela svarstaket,
inte en förhandsuppgift om faktisk kostnad.

Ett exakt PR-bas/head-par har en beständig idempotensnyckel. Högst ett
leverantörsförsök görs; ingen reservleverantör eller automatisk rerun.
Transportfel, nekad leverantör, okänd usage eller misslyckad bokföring bevarar
reservationen/osäkerheten. Ingen osäker kostnad sätts till0. Känd usage bokförs
även om utlåtandet är ofullständigt/ogiltigt. Katalogens cachepriser och
avlästa cachetokens används i kostnad och logg.

Ett giltigt utlåtande måste namnge exakt head och alla filer utan dubbletter.
Detta är granskarens täckningsdeklaration, inte ett kryptografiskt bevis på
att modellen förstått varje rad. JSON/coveragefel eller ett trunkerat svar
är inget godkännande. CI får kvitto med leverantör/modell, logg-id, inputhash,
bas/head, pris, tokens, kostnad, utlåtande och verifierad workflow-run.
Flyttas PR:en under granskningen behålls kostnadskvittot men det markeras inaktuellt.

Offerten är inte en budgetreservation och en grön kod-CI är inte en livegranskning.
Kvitto publiceras som privat GitHub Actions-artefakt; ingen bred PR-skrivrätt behövs.
Codex kan sedan länka verkligt utfall, aldrig hitta på Kimi-ACK.

## Exakt aktiveringsförslag — inget av detta är utfört

1. Oberoende granskning och grön CI på den nya PR:ens exakta sluthead.
2. Ägarens merge/driftbeslut för just denna nya C-listade leverans.
3. Driftsätt `pr-granskare` från godkänd main med tillhörande låsfil och
   befintliga växelberoenden. Funktionen är avstängd som standard.
4. Sätt endast serverflaggan `ZEUS_KIMI_REVIEW_ENABLED=1` efter uttryckligt ja.
   `verify_jwt=false` i den nya endpointens config behövs för GitHub-OIDC;
   funktionen verifierar själv signatur och alla identitetsvillkor före DB-läsning.
   Den gamla endpointens config ändras inte.
5. Återanvänd befintlig main-skyddad zeus-readback-miljö, befintliga
   serverhållna Supabase-/Moonshot-nycklar och befintliga budgetvärden.
   Inga App-/secret-/IAM-/ruleset-/bypassändringar behövs eller föreslås.
6. Kör först manuellt offertläge för660 på faktisk aktuell head. Verifiera
   offert, pris och kostnadstak innan execute=true. Kör sedan exakt ett
   betalt prov inom bekräftad reservation. Läs tillbaka logg-id, modell,
   tokens/kostnad och terminalt kvitto; kontrollera ny head/CI före varje ACK.
   Prov utan identitet/fel workflow ska nekas utan ledger-/leverantörsanrop.

Bootstrap-blockeraren är verklig: Kimi kan inte startas genom en oaktiverad
väg för att först granska den vägen. Denna PR kräver därför en redan tillgänglig
oberoende granskare/session eller ett uttryckligt, avgränsat ägarundantag för
just bootstrap-leveransen. Bygguppdraget är inte automatiskt ett sådant undantag.
Inget undantag för660/673 eller generell självgranskning följer med.

## Faktiskt verifierat hittills

Isolerade prov: signatur/claims, nekat gammalt läs-workflow, budget-/prisspärr,
offertbindning, reservation före anrop, försiktig osäkerhetsbokföring,
cacheusage, återläsning av avräkning, idempotens och full täckning.
Klientprov täcker blobhash/UTF8, ofullständiga listor, headbyte före/efter
betalning, hemlighetsfria fel och ingen automatisk omkörning.

Det lokalt återlästa riktiga660-underlaget påc2d10b8 hade20filer och cirka1MB.
Med registrerade33/165kr per miljon in-/uttokens gav ett isolerat offertprov
cirka35,38kr konservativ reservation. Detta använde simulerad DB/HTTP och
orsakade ingen kostnad. Nytt liveutfall, tokenantal och faktiskt belopp är
fortsatt okända. Aktivering, ny merge och produktionsprov är inte utförda.
