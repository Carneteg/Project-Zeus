# codex-inget-fastnar-476

L1.0 Inget fastnar, klass C. Kodgranskaren granskar och mergar. Separat sha256-bundet drift-ja krävs. Återställ med supabase/rollback/476_inget_fastnar.sql.

Codex bygger, Claude är reserv. Isolerad SQL-prövning och oberoende granskning före merge.

## Drift och uppföljning

Kräver 261, 269, 361, 404, 431 och 475. Kontrollera baslinjen på nytt före versionsbindningen om 470 går före.
Jobbet hoppas över vid alla händelser tills repovariabeln ZEUS_INGET_FASTNAR_AKTIV är true.
Sätt den först efter drift-ja och verifierad SQL-drift av 476. Ta bort den före rollback.
Första aktiva körningen
utan tidigare puls ger larm. Två olika hjärtslag i agent_events följs av Actions varje halvtimme och
zeus_morgonvakt_476 dagligen 06.17 UTC. Timsvepet körs sju minuter över hel timme.
Se stopplistan som administratör med `select * from public.zeus_stopplista_476`.
Kontrollera att det finns en mätning varje timme och att högsta värdet är under tio i sju hela dygn.

```sql
select date_trunc('hour',created_at) as timme,max((data->>'stopp')::int) as antal
from agent_events where event_type='vakt_476' and created_at>=now()-interval '7 days'
group by 1 order by 1;
```

Tjänsterollen öppnar överlämningar med zeus_overlamna_476. Nyckeln ska vara stabil. Ange faktisk
granskningsrunda, tidsgräns, nästa steg och eventuell gren. Skrivaren är låst även när reserven tar över.
Återanvänd samma nyckel vid nästa observation. OM kvitterar med zeus_leveranskvittens_475 och exakt
leverans_sedan_475. Avsluta med zeus_avsluta_476 och prefix sha, ci, kommentar, pr eller rad följt av
kolon och ID (för rad tabellnamn och UUID med kolon emellan). Anroparen kontrollerar att referensen
styrker resultatet. Actions verifierar att PR är stängd på GitHub innan den kvitteras som löst.
GitHub-token har endast läsrätt. 361:s identifierade främmande push ger ägarkort vid svepet.
GitHub måste själv skydda grenar mot externa pushar. Okända aktörer på delat konto går inte att särskilja.

Händelsedrivna körningar läser kvittenser från 475. Granska tid, körnings-ID och fördröjning i sekunder
för event_type om_puls_476 före ett separat verifieringsbeslut om zeus.om_verifierad=ja i cron-sessionen.
Utan mätning och beslut är fyratimmarsregeln av. En arbetsdag är tio arbetstimmar. Helgdagar följer
svensk kalender. 261 behåller sina egna spärrar. Händelser med omedelbart larm anmäls av betrodd
tjänst till zeus_akut_476 med stabilt rad-ID och drift_nere, sakerhetsfynd, stripe_live_positiv eller datalacka.

**Ingen Edge-publicering i denna leverans.** Efter separat ja krävs verifierad avsändardomän för ägarens
adress i Resend, AGARENS_EPOST och RESEND_API_KEY i Edge samt pg_net, Vault-posten service_role_key
och zeus.agarlarm_aktiv=ja i databasen. Inga värden läggs i repo. Prova först med simulerad transport.
Samma nyckel används vid återförsök under Stockholmsdygnet. Kontrollera reserverade men okvitterade
platser manuellt vid dygnsskifte för att undvika dubbelsändning. Vid rollback stoppas först larmvägen
och schemat i GitHub, sedan återställs 476 före 475. Historik bevaras i underlag och 431:s frågor.

**Rättelse 2026-12-25 (Claude, ägarens ja till publicering och påslagning).** Vault-posten service_role_key ska
inte innehålla tjänsterollens nyckel. Den är 32 slumpade byte som databasen skapat, och Edge-funktionen känner bara
igen dess SHA-256. Nyckeln kan bara utlösa larmanropet. `ALTER ROLE … SET zeus.agarlarm_aktiv` nekas av Supabase,
så inställningen sätts i kommandot för båda cron-jobben som kan ringa:
- zeus-vakt-476: `set zeus.agarlarm_aktiv='ja'; select public.zeus_vakt_476()`
- zeus-morgon-476: `set zeus.agarlarm_aktiv='ja'; select public.zeus_morgonvakt_476()`

Morgonjobbet behövs, eftersom larmet att timsvepet har stannat annars aldrig mejlas medan svepet står still.
Stäng av genom att ta bort `set`-delen i båda. Ett akutlarm som skapas mellan svepen mejlas vid nästa timsvep
(minut 07) om någon av dygnets två platser är ledig, annars nästa dygn.
Publicera alltid agarlarm med verify_jwt=false (supabase/config.toml); annars svarar Supabase 401 och larmet blir tyst.

När ägarkortet redan har skapats kan OM fortfarande kvittera den utestående leveransen med
zeus_om_kvitto_476 och exakt om_sedan_476. Det avslutar R6 utan att kvittera ägarens beslut.
Om en öppen PR har fått en ny händelse och inget hinder kvarstår använder Actions verifierad head som bevis.
