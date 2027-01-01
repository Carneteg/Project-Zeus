# Bevaka verkligt utfall för schema, råd, byggorder och QA

Codex på codex/drift-1229 från 55a7f311. Reserv Claude. Förslag med lokala prov. Nästa steg är granskning och CI. Ingen egen merge, drift eller omkörning i produktion.

## Verifiering

Kontrollera var 15:e minut att cron.job_run_details visar genomförd körning för zeus-utfall-529. Jämför senaste utfall_529 i agent_events med select * from public.zeus_utfall_529(now()). Bara ändrat läge ger en ny rad. En tom lista är ingen leveransbekräftelse. Kontrollera ersättande uppdrag, beslut, QA och leveranskvitto separat. Schemakontrollen gäller lokal dag med 20 minuters frist. Ett dygnsskifte avslutar bevakningen av gårdagens schematid.

Zeus utreder tekniska hinder senast vid nästa morgongenomgång. Projekt-vd följer upp utebliven aktivering inom mandat och eskalerar till ägaren vid saknat beslut. Arbetsförmåga kontrolleras för väntande projektuppdrag. Ingen automatisk utökning av molnets behörighet. Blockerade uppdrag före köläggning behöver även kontrolleras mot dispatchens grind i 364.

Nattens rökprov har ett eget mål för PR och merge. En uppnådd merge får inte ersätta leveransbeviset. Följ upp saknade QA-rader i zeus_rollhandelse_fran_rokprov och kontrollera dess varningar. Kontrollera båda K1-resultaten, därefter webbläsarkraven och projektbunden besöksrad. Dölj aldrig ett fel genom att sänka kraven.
