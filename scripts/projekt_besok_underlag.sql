-- Gemensamt läsunderlag för 091:s sidvisningar och 376:s kvitton. Inga databasobjekt installeras.
-- Samma snapshot, projekt och (från, till] för råvärdet och båda delmängderna.
prepare projekt_besok_underlag(uuid, timestamptz, timestamptz) as
with indatavarde as (
  select $1 as projekt_id, $2 as fran, $3 as till
), urval as (
  select i.*,
         case
           when projekt_id is null or fran is null or till is null
             or not isfinite(fran) or not isfinite(till) or fran >= till
             or till > statement_timestamp() then 'ogiltigt_urval'
           when not exists (
             select 1 from public.board_projects p
             join public.zeus_projektbyggen b on b.project_id = p.id
             where p.id = i.projekt_id
           ) or not (
             coalesce(public.is_admin(), false) or (
               not row_security_active('public.zeus_projekt_besok'::regclass)
               and not row_security_active('public.zeus_projekt_leveranskvitton'::regclass)
             )
           ) then 'underlag_otillgangligt'
           else 'avlast'
         end as status
  from indatavarde i
), klassade as (
  select exists (
    select 1 from public.zeus_projekt_leveranskvitton k
    where k.project_id = b.project_id and k.besok_id = b.id
  ) as tekniskt_prov
  from public.zeus_projekt_besok b
  join urval u on u.projekt_id = b.project_id and u.status = 'avlast'
  where b.typ = 'sidvisning' and b.created_at > u.fran and b.created_at <= u.till
), summering as (
  select count(*) as raa,
         count(*) filter (where tekniskt_prov) as tekniska,
         count(*) filter (where not tekniskt_prov) as oklassificerade
  from klassade
)
select jsonb_build_object(
  'projekt_id', u.projekt_id, 'fran_exklusiv', u.fran, 'till_inklusiv', u.till,
  'status', u.status,
  'sidvisningar_091', case when u.status = 'avlast' then s.raa end,
  'tekniska_sidvisningar_376', case when u.status = 'avlast' then s.tekniska end,
  'oklassificerade_sidvisningar', case when u.status = 'avlast' then s.oklassificerade end,
  'verifierade_kunder', null
) as rapport
from urval u cross join summering s;
