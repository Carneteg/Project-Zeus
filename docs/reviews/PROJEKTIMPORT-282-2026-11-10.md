# Projektimport 282 — veckopunkt 4

Ägaruppdrag: #143/6759058328 och direkt chatorder 10 november 2026 att
implementera/provköra237 och föra in den om kontrollerna är godkända.
Skrivägare: Codex/root, START #143/6759116355 och tillägg6759249573.
Bas: `22bf93e315a717aa321c65b88a924a9c5875ef6f`.
Normal mainintegration bevarar även `6e045d801b192f9ed9e6805af3456ed4a58add22`
(#702); båda sidornas README-/lärdomsnotiser behålls.
Detta är intern verifiering enligt #681, inget oberoende AI-ACK.

## Rotorsak och slutdiff

Natt10nov: projektimportens22fall avbröts av en gemensam budgetfixtur.
500kr kunde inte importeras mot provtak2500 med3000redan inräknat.
Runtimegrinden nekade korrekt; verkligt totaltak5000ändras inte här.

282 patchar enbart kroppen i den privata
`zeus_fore265_selftest_projektimport_237()`. Före-kroppens MD5 är
`05081b5aae45202c43ff95ab0ca5caed`, verifierad både i lokal fullreplay och
produktionskatalogens metadata. Avvikande definition stoppas före skrivning.
Omedelbart före det positiva standard500-provet sätts den transaktionslokala
provramen till samma aktiva projektpopulation som importen räknar, plus500.
De tidigare2500/2501-/noll- och senare negativa summaproven är kvar.

265-wrappern omdeklareras med exakt oförändrad kropp och metadata, så att
driftförberedarens befintliga parser väljer samma riktiga22-fallsprov.
Före-versionens kroppshash `9245a29432a132d0f4c86e954aa3488a` krävs.
Det skapas ingen ny app-RPC eller nattlig svit. Historisk237/265,
runtimeimport, wrapperflagga, owner, ACL, search_path och5000-tak bevaras.
271/268/279–281 ingår inte i denna leverans.

## Prov och acceptans

- Faktisk Postgres16 med projektets Supabase-stubbar, utan nätverk.
- 0/2000/3000/5000 aktiva budgetar samt pausad och självmarkerad population.
  Båda sessionstyperna: direktSQL och `session_user=authenticator`.
  Två körningar per variant; exakt22gamla namn, samtliga positiva fall gröna.
- Gamla fixturen ska ge det exakta0/22-felet vid3000.
- Borttagen runtime-summaspärr ska fångas av budgetfallet (21/22),
  medan den positiva uppställningen fungerar. Detta prövar risken att en
  dynamisk provram annars skulle dölja ett riktigt säkerhetsfel. Utan sidoeffektsisolering kunde den felaktigt tillåtna
  summa237-importen slumpmässigt ta den positiva importens plats i infrakön.
  Ett transaktionslokalt provtrigger fördröjer bara denna syntetiska rad i
  mutationsvarianten. Därmed krävs att exakt budgetfallet blir rött och alla
  övriga21fall gröna; inga ursprungliga assertioner ändras. Triggern ingår
  inte i migrationen eller produktion.
- Public/vault-bastabeller jämförs som fullständiga kontrollsummor efter
  varje variant. Budgetinställning, claims och265-flagga ska återställas.
- Verklig katalogparitet före/efter, identisk wrapper/ACL/owner/search_path,
  idempotens och exakt återställning med `supabase/rollback/282_*.sql`.
- Befintliga237ägar-/mutations-/tvåsessionsprov kvar i fulla `selftest.sh`.
- Driftförberedarens riktiga parser/beroenden och negativa versions-/ja-prov.
- Fyra obligatoriska kodjobb ska vara gröna på exakt publicerad sluthead.

Faktiska slutresultat rapporteras på PR:en före merge. Specifikation av ett
prov är inte bevis på att det har körts. Lokalt PostgreSQL-prov ersätter inte
Supabase-gren eller produktionstorrkörning.

### Utfört lokalt

Postgres 16 utan nätverk: samtliga 12 normala kombinationer av population och
session gav 22/22 två gånger, med identiska testnamn och återställda
public/vault-fingerprints, inställningar, claims och 265-flagga. Den gamla
fixturen reproducerade exakt 0/22 vid 3 000 kr i båda sessionstyperna, två
gånger. Summaspärrmutationen gav exakt budgetfallet rött och övriga 21 gröna
i båda sessionstyperna, två gånger. Matrisen passerade även efter att 276
applicerats enligt CI:s uppskjutna ordning. Körningsloggen verifierar faktisk
`session_user` som postgres respektive authenticator.

Katalogprovet passerade: endast delegatkroppen ändras, inga nya funktioner,
oförändrad wrapper/ACL/owner/search_path, idempotens och exakt återställning.
Det separata tvåsessionsprovet väntade på rätt budgetlås och passerade.
201 relevanta Pythonprov passerade, inklusive driftförberedarens negativa
JA-/versionsprov. Shellsyntax och diffkontroll är godkända.

Den oförändrade main-basens hela `selftest.sh` passerade med 163 sviter och
1 289/1 289 kontrollfall. Detta är baslinjebevis, inte den nya kandidatens
fulla CI eller produktionsnatten. Ny obligatorisk CI följs på PR:ens exakta
sluthead. Supabase-gren och produktionsprov är ännu inte genomförda.

## Risk, återställning och exakt införande

Risk behandlas som **kritisk** tills C-/riskprövningen är klar: dynamiskDDL
ersätter en privat security-definer-testkropp som kan skriva provbudget och
importera syntetiska projekt inom sitt rollbackblock. Ingen runtimegrind
ändras, men felaktig rollback eller försvagat negativprov är blockerande.
Okänd source hash/wrapper ger stopp. Ny adapter, modellkörning, kostnadsram,
nyckel eller grant ingår inte.

1. Läs aktuell main/PR/ägarscope. Verifiera SQL-/rollbackhashar och exakt
   sluthead, alla negativa prov och samtliga obligatoriskaCI.
2. Kör endast282i en uttryckligt godkänd Supabase-testgren; verifiera22/22,
   katalog-/dataparitet, idempotens och exakt återställning där.
3. Slutför kritisk ägar-/mergeprövning. Inget implicit drift-ja skapas från
   #681. Eventuell kostnadsbekräftelse är separat från kod-/mergeuppdraget.
4. NormalPR-merge till skyddadmain. Verifiera mergad kodversion/CI.
5. Genuint versionsbundet beslut och `DRIFT_JA.json` för endast282.
   Kör befintlig `zeus-drift-godkand`: först rollback-torrkörning, sedan
   installation,22/22efterprov, lagradSQL-hash och oförändradeadvisors.
6. Kvitto med STATUS/karta enligt befintligt flöde. Nästa verkliga natt
   redovisas separat; övriga13röda sviter blir inte gröna av denna rättning.

Återställningspaketet tar bort exakt det nya fixturtillägget och kräver att
den tidigare kroppshashen återfås. Ingen DROP/DELETE, historik- eller
testborttagning behövs; wrapper och privilegier lämnas kvar. Paketet är inte
automatiskt godkänt att köras i produktion: samma ägar-/driftgrindar gäller.
Vid regression stoppas installationen; en redan införd282återställs genom
en särskilt versionsbunden framåtriktad återställning i det ordinarie flödet.

Byggt, mergat, installerat och verifierad natt är separata tillstånd.
Chat-/CI-/infrastrukturkostnad i kronor är okänd; inga betalda modellprov
eller nya modellreservationer startas av denna rättning.


## Aktuell köavstämning 10 november, efter #648

Ägarens aktuella uppdrag är att synka och slutföra befintliga #703 efter
#708, #694 och #648. Main 639ea76 bevaras genom normal merge. SQL-/rollback-
källorna är oförändrade mot nativeprovet på 023a09e: SHA256 fc13ce37578f10ba891e74be170b6548d7eb919ebb1652816e299fe0f3773150
respektive c40c241832e63429ad728253ca4da1e1e1989d9db15f32b88c4a92682e9f8c9c.
Det faktiska [nativekvittot](https://github.com/Carneteg/Project-Zeus/pull/703#issuecomment-6760797171)
ersätter ovanstående daterade uppgift att Supabase-prov återstår. Sex
populationer gav 22/22 två gånger via direkt SQL, gammalt fel 0/22 och
summaspärrmutation exakt 21/22; katalog/idempotens/återställning gröna och den
egna grenen borttagen. Ingen ny kostnadsbärande provgren skapas i detta pass.
Verklig ägar-HTTP-inloggning eller ny produktionsnatt påstås inte.

Geminis High om permanent trigger med temporär funktion är rättat i 2407dc1:
public.zeus_prov282_delay_bad_import skapas endast i rollbackprovet och saknar
appgrants. Två Medium om imp-typen gäller inte: den hashbundna delegaten
har imp text, vilket är set_config:s avsedda typ. Ingen SQL ändras för dessa
hypotetiska typer; inga tester tas bort. Nuvarande CI provar den sammanslagna
migrationskedjan inklusive 279–281 och 283 med båda 282-regressionerna kvar.

SQL 282 saknar fortfarande eget hashbundet DRIFT_JA i aktuell main.
Köstädning eller QA-kostnadsja registreras aldrig som ett sådant driftbeslut.
Innan installation behövs ett verkligt ja för ovanstående SQL-hash; då följer
produktionstorrkörning, efterprov, advisors och kvitto enligt befintlig grind.
# Ny rättning 13 november

Den tidigare282-hashen nedan gav21/22 vid driftens population; inget
installerades. [Ny platstaksfixtur och namngivna felutskrifter](282-fix-2026-11-13/README.md)
är en separat kandidat med nya hashar och krav på nytt ägarbeslut.
Äldre prov-/godkännandekvitton här är historik för sina angivna bytes.
