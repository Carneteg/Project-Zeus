# M1: godkänd natt, paus och separata prov

Tobias godkände kriteriet den 15 november 2026 och beställde därefter
”inför och verifiera kriteriet”. Beslutet är registrerat i
[#143/6897439544](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-6897439544).
Detta dokument beskriver implementationen i den befintliga nattkandidaten.
Det är inget godkännande av molnaktivering, merge eller produktionsinförande.

## Vad som krävs

En **Godkänd natt** kräver en komplett godkänd ordinariekörning, molnet på
och ett godkänt 299-aktiveringsprov i samma pass. Provet binds till
körningens funktioner, konfiguration och rapporterade molnworker-version.
Ingen äldre aktiveringskvittens återanvänds. Okänd eller saknad version,
saknat resultat, felaktigt loggkvitto, avbrott, timeout och verkliga testfel
kan inte ge grönt. Ett pass utan `finish` förblir ofullständigt även om alla
svitrader redan har skrivits.

Vid ägarens molnpaus, en komplett godkänd ordinarieprofil och endast
299:s kända pausfel visas **Pausad**, aktivering **ej verifierad**.
Det räknas inte som grön natt eller grönt stabilt dygn. Ett verkligt
ordinarie- eller aktiveringsfel ger `failed` även under paus; ett blandat
eller okänt fel göms inte bakom pausstatus.

## Tre delar i samma rapport

`zeus_natt.assessment(pass_id)` redovisar alltid:

| Del | Ordinarie natt | Separat underhåll |
| --- | --- | --- |
| `ordinary` | Alla vanliga sviter körs och räknas | Inventerade, inte körda |
| `activation` | 299 körs i samma pass | Inventerad, inte körd |
| `maintenance` | 226 står kvar som `not_scheduled` | 226 körs med sina oförändrade assertioner |

Varje katalogpost får en journalpost. `not_scheduled` betyder uttryckligen
inte körd: 0 assertioner, ingen loggkvittens, aldrig ett godkänt 0/0-test.
Ingen testfunktion, testbenämning eller assertion tas bort. Gruppens
`expected`, `executed`, `passed`, `failed` och `not_scheduled` redovisar
skillnaden mellan inventering och verklig körning.

Den befintliga `command()` väljer ordinarieprofilen uttryckligen. Det nya
`maintenance_command()` ger ett separat manuellt underhållskommando;
inget extra schema skapas. 226:s befintliga skydd kräver fortfarande ett
lugnt underhållsfönster. Kommandot ändrar ingen molnflagga för att åstadkomma
det. Ett godkänt underhållsprov ger `maintenance_passed`, inte en godkänd natt.

Underhåll sparas enbart i den privata journalen och rapporten. Det skriver
inte falska nattkvitton i `zeus_selftest_logg` och ändrar inte äldre nattloggar.
Det kan därför varken ensamt skapa en grön legacy-dag eller göra en redan
godkänd natt röd. Ordinarieprofilens H1-passkontroll står röd tills hela
natten är godkänd och skyddar de befintliga legacy-konsumenterna.

## Versions- och kvittobindning

Vid start sparas en kontext med:

- digest över publika runtimefunktioners definition, ägare och ACL;
- digest över inställningarnas namn/värden;
- molnworkerns rapporterade namn, enabled och Git-version.

Inga Vault-poster, modellnycklar eller externa tjänster läses. Rapporten
räknar om bedömningen från varje förväntad svit, dess källhash, resultat
och motsvarande loggrad. Ändrad runtime, konfiguration, worker-version eller
svitkatalog gör kvittot oanvändbart som aktuellt bevis. Saknad eller ändrad
resultat-/loggrad ger fel. En sparad `pass.status` är historik; använd
`assessment` för en aktuell bedömning. Rapporten skriver inte om historiska
pass eller legacy-loggar när den läses.

Workerns Git-version är den version workern rapporterat; den är inte en
ny kryptografisk attestering. 299 är det befintliga läsande aktiveringsprovet,
inte ett fullständigt bevis på GitHub-dispatch, modellkörning eller leverans.
Rapporten anger därför alltid `continuous_delivery_verified=false`.
En grön natt är endast en förutsättning för stabilitet, inte ensam ett bevis
på 24 timmars autonom leverans.

## Verifiering och införande

`acceptance_probe.py` provar positiva och negativa fall med uttryckliga
syntetiska sviter och worker-versioner i en nätlös engångsdatabas.
`mutation_probe.py` prövar också försvagningar av pausklassning,
aktiveringsresultat, worker-version, underhållsstatus och kvittoidentitet.
Varje mutant måste först ha en godkänd originalkörning; installations- och
fixturfel räknas inte som fångade mutationer.

`tests/test_nightly_isolation.py` kör dessa prov och H1:s A/B-prov mot de
riktiga legacy-konsumenterna i befintlig Postgres 16-CI. Docker saknas eller
ett prov faller: CI ger fel, inte skip. `real_suite_probe.py` kör dessutom
den hashbundna migrationsbasens riktiga sviter med separat underhåll.
Exakta resultat och versionshashar finns i `verification.json`.

Schema och funktioner ligger fortsatt privat, med RLS och utan åtkomst för
anon, authenticated eller service_role. Ingen produktions-SQL, molnaktivering,
ny kostnadsreservation eller ändring av befintliga scheman ingår i rättningen.
Införandet kräver fortfarande slutgranskning av exakt head och ordinarie
versionsbundna kvalitets- och driftgrindar.
