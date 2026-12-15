# codex-v3-leveranskvittens

V3 Ärenden utan mottagare, klass C. Tobias mergar. Separat sha256-bundet drift-ja krävs. Återställ med supabase/rollback/475_leveranskvittens.sql.

Codex bygger, Claude är reserv. Isolerad SQL-prövning och oberoende granskning före merge.

## Kvittens och uppföljning

Mottagaren kvitterar via betrodd tjänst med `zeus_leveranskvittens_475(id, ansvarig, leverans_sedan_475)` för den lästa tilldelningen. Tjänsten ska bara kvittera faktisk leverans. Ingen sändare till Claude eller Codex ingår. Enbart tilldelning ger ingen kvittens.

261:s svep använder samma modellval, stopp och försöksgränser. En utebliven modell innebär väntan fram till nästa svep eller 48-timmarsgränsen. Vid 48 timmar går ärendet till ägaren före 426:s reservval. 269 återanvänder kort för samma signatur. Rollback behåller kvittenshändelser, utredningar och beslut. Den återöppnar inga ärenden.

Mät dagligen efter svepet i två veckor. Målet är noll varje dag. Räkna öppna arbetsärenden och incidenter hos externa mottagare utan kvittens eller rörelse. Kontrollera också att en eskalering verkligen har en fråga.

```sql
select count(*) as utan_mottagare
from public.zeus_arende a
where a.status in ('oppen','pagar') and a.klass in ('arbete','incident')
  and a.skapad_at < now() - interval '48 hours'
  and ((a.ansvarig not in ('zeus','agaren') and a.kvittens_av_475 is distinct from a.ansvarig
        and a.leverans_sedan_475 < now() - interval '48 hours')
    or (a.ansvarig='agaren' and a.eskalerad_at_475 is not null and not exists (
      select from public.zeus_arende x join public.zeus_agarbeslut b on b.bunt='utredning269:'||x.id
      where x.signatur=a.signatur)));
```
