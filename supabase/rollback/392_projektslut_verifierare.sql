-- Återställ 392. Aktiva anspråk upphör; ärenden, omtag och tidigare prov består.
-- I en transaktion så att pågående rapporter inte kan hamna mellan arkiv och borttagning.
lock table public.zeus_projektslut_prov_392 in access exclusive mode;
insert into public.agent_events(event_type,data)
select 'projektslut_aterstallt_392', jsonb_build_object(
   'arende_id',arende_id,'project_id',project_id,'forsok',forsok,'nasta_at',nasta_at,
   'resultat',resultat,'rapporterad_at',rapporterad_at,'omtag_id',omtag_id)
from public.zeus_projektslut_prov_392;
drop function public.zeus_selftest_projektslut_392();
drop function public.zeus_projektslut_rapportera_392(uuid,uuid,jsonb);
drop function public.zeus_projektslut_fornya_392(uuid,uuid);
drop function public.zeus_projektslut_hamta_392(uuid);
drop function public.zeus_projektslut_bindning_392(uuid);
drop table public.zeus_projektslut_prov_392;
