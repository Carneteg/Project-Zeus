# Kimi: korrekt före-version, 2026-11-09

Status: byggd och lokalt testad. Inte mergad, aktiverad eller verifierad i drift.
Uppdrag: #681 M4, verkligt High-fynd i #678 kommentar6734298522.
Ansvarig byggare: Codex/OpenAI. Ingen annan modell eller oberoende granskare har arbetat i detta delspår.

## Felet och ändringen

PR-filernas före-version ska läsas från GitHubs merge-base, eftersom PR-filförteckningen använder trepunktsjämförelsen. Det gamla skriptet läste före-blobbar från rapporterad base.sha. När basgrenen ändrat en PR-berörd fil efter förgreningen gav det fel underlag.

Skriptet läser nu /compare/<låst base>...<låst head>?per_page=1 och verifierar att svarets base_commit matchar samt att merge_base_commit har full SHA. Före-blobbar läses från merge-base; efter-blobbar läses fortsatt från head. Aktuell base_sha behålls separat för kontroll före offert/betalning och befintlig offert-/idempotensbindning.

Merge-base sparas i befintliga context och ingår därmed i den befintliga packet_sha256. Paketets schema och Edge behöver inte ändras. Jämförelsefel avbryter före offert; ingen återgång till basgrenens felaktiga före-version.

Officiell semantik: https://docs.github.com/en/rest/commits/commits#compare-two-commits

## Bevis

Utgångsversion: 2bd7038d826e2489321dc5b997ef54835407cc50.

1. Nytt regressionsprov på den oförändrade skriptversionen misslyckades med faktisk assertion: before var print("senare ändring på main") i stället för print("före").
2. Efter rättningen: python3 -m unittest discover -s tests -p test_kimi_review.py -v: 25/25 OK.
3. Återfallsmutation: återinförandet av tree(api, base) i före-läsningen gav exakt ett avsett assertionfel, inga körfel (1/1 fångad).
4. Statisk AST-analys: 2/2 Pythonfiler.
5. Negativa prov: saknad/felaktig merge-base, fel jämförelsebas, läsfel, basbyte under insamling eller efter offert stoppar före betalt anrop. Renamnning, borttagning, lika base/merge-base, blobhash, ofullständiga urval, sekretessgräns och bevarat kostnadskvitto prövas.
6. Skrivskyddad riktig GitHub-jämförelse: {"base":"2bd7038d826e2489321dc5b997ef54835407cc50","merge_base":"3efbfd2d0a38e5c85bde8609213371917fe34c9d","head":"a19975ec421d372783d65212c0edc17ec6fff918","status":"diverged"}. Detta bevisar API-format/olika baser, inte ett betalt Kimi-prov.

SHA256 scripts/kimi_review.py: b7ffcb9b108c3b225717c6644c8c5c834fdb6a02ee16c2420f720eb90c5a953f
SHA256 tests/test_kimi_review.py: 42a5b37036f9f08fa29eb1147c8fcbe6d4baa6271aa80dd19b707003cab1f7c3

## Gränser, risk och nästa steg

Rättningen använder ett ytterligare skrivskyddat GitHub-anrop. För stor eller oläslig jämförelse avvisas av befintlig storleks-/transportgräns. Ingen PR-kod exekveras.

Inga workflows, Edge-filer, databaser, nycklar, kostnadstak eller aktiveringsflaggor ändras. Obligatorisk AI-ACK återinförs inte. Kimi är inte startad för detta prov. Intern verifiering kallas inte oberoende granskning.

Hög risk bedöms för felaktigt säkerhetsunderlag. Exakt-head-CI och separat granskningsutfall redovisas på PR:en före eventuell merge. Känd aktiverings-/pris-/åtkomststatus från #678 är inte omverifierad. Ångra med revert-PR; ingen databasåterställning behövs.

Utvecklingsplattform/CI-kostnad: okänd. Inga Zeus-modellanrop eller kostnadsreservationer skapade.
