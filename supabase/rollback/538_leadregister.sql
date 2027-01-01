-- 538: tillbaka till läget före 538. Stoppar om registret har tagit emot något utanför prov och det finns personuppgifter kvar,
-- eftersom de i så fall måste hanteras först. Spärrlistan (077) och ägarens notiser (431) står kvar. Kör i en transaktion.
-- En andra körning ändrar ingenting.
do $ater538$
begin
  if to_regclass('public.zeus_lead') is null then
    return;
  end if;
  lock table public.zeus_lead in access exclusive mode;
  if exists (select 1 from public.zeus_lead where not prov and avidentifierad_at is null) then
    raise exception '538: registret har riktiga leads kvar. Avgör vad som ska sparas först.';
  end if;
  if to_regclass('cron.job') is not null and to_regprocedure('cron.unschedule(text)') is not null then
    perform cron.unschedule(jobname) from cron.job where jobname = 'zeus-lead-gallra-538';
  end if;
  drop function public.zeus_selftest_leadregister_538();
  drop function public.zeus_lead_gallra_538();
  drop function public.zeus_lead_radera_538(uuid, uuid, boolean);
  drop function public.zeus_lead_avidentifiera_538(uuid, text);
  drop function public.zeus_lead_utfall_538(uuid, uuid, text);
  drop function public.zeus_lead_ta_emot_538(uuid, text, text, text, text, text, text, text, uuid);
  drop function public.zeus_lead_saljpaus_538(uuid, boolean);
  drop function public.zeus_lead_lage_538(uuid, text);
  drop function public.zeus_lead_uppgifter_538(uuid, text, text, text[], text, text[]);
  drop table public.zeus_lead_handelse;
  drop table public.zeus_lead_meddelande;
  drop table public.zeus_lead;
  drop table public.zeus_lead_projekt;
end $ater538$;
