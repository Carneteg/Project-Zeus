# 555: flerobjektsinventering och ärlig godkännandekälla

Uppföljning inom Tobias beställning att slutföra och driftsätta #555. Byggare för denna rättning är Codex; Claude behöver granska exakt sluthead enligt ROLLER.md. Ingen SQL-migration eller databasbehörighet ändras här.

## Verifierat fel

Qodos fynd i #555/6802173813 stämmer. På den gamla grinden gick hela `forbered` igenom med en hashbunden lågriskpost och mall900 plus:

```sql
revoke all on table zeus_mall_rad, public.zeus_workspaces from service_role;
```

Utfallet var `lagrisk=true`, klass `BK-A`. Inventeringen och katalogfrågan saknade `zeus_workspaces`. Det räcker inte att det första målet är en ny tabell: det andra är befintligt och kan få sin behörighet borttagen. Reproduktionen använde bara Python och ett tillfälligt git-repo; ingen SQL exekverades i någon databas.

## Rättning

- Lågriskinventeringen avvisar flera mål i samma GRANT/REVOKE/DROP/ALTER-sats som osäkra. Skriv separata satser för fullständig inventering, eller använd den separata uttryckliga ägarvägen. Vanliga funktionssignaturer, även komman och nästlade typparenteser, fungerar fortfarande. Komman mellan roller efter FROM/TO är inte flera mål.
- Byggarens lågriskpost får aktören `Zeus lågriskgrind`, inte `Carneteg`. Jobbartefaktens läsare kontrollerar att aktören stämmer med lågriskflaggan; ett byte av tillståndsgrund avvisas.
- Planhuvudet skiljer lågriskposter från ägarens ja, även i blandade planer. STATUS-raden och det maskinläsbara kvittots verified_by skriver inte att byggarens post är ett nytt ägar-ja. Explicit ägar-ja behåller tidigare innebörd och format.

Ägarordern för #734 är en separat fråga: Tobias beställde uttryckligen merge och produktion av den PR:en och rättade numret från736 till734 i Codex-chatten. PR:ens enda migration är287 med oförändrad e06ede…-hash. Det är en verklig beställning; inget nytt ägarcitat hittas på. Detta ursäktar inte det oberoende säkerhets-NACK som missades före 287-installationen. 287-jobbet är nu pausat och det fyndet kvarstår, utanför denna Python-rättning.

## Prov

`python3 -m unittest tests.test_drift_lagrisk tests.test_zeus_drift_godkand tests.test_drift_package_699`:132 tester OK.

Nya regressioner går genom hela förberedelsen för flerobjekts-REVOKE, GRANT, DROP TABLE och DROP FUNCTION. Varje fall stoppas som lågrisk och bevarar den uttryckliga ägarvägen. Befintlig positiv BK-A och samtliga tidigare fall finns kvar. Komman i en enskild funktionssignatur prövas separat. Plan, STATUS, maskinkvitto och överföringen mellan jobb prövas för både lågrisk och ägar-ja, inklusive avvisning av motsägande aktör/flagga.

CI och motpartsgranskning på det exakta slutheadet krävs före merge. Inget oberoende själv-ACK påstås av byggaren.
