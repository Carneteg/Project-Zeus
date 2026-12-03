-- Fas A. Den ordinarie 390-fixturen har redan öppnat A:s tekniska ärende.
begin;
set local statement_timeout = '10s';
do $a$
declare
  a constant uuid := '39000000-0000-4000-8000-000000000001';
  b constant uuid := '39000000-0000-4000-8000-000000000002';
  teknik uuid := (select arende_id from zeus_projektledare_arbete_390 where project_id = a);
  affar uuid;
  svar jsonb;
begin
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  affar := zeus_agarbeslut_skapa_v2(jsonb_build_object(
    'typ', 'ovrigt', 'fragat_av', 'claude', 'project_id', a,
    'rubrik', 'Välj kundgrupp för A', 'forklaring', 'En annan kundgrupp ändrar inriktningen.',
    'rekommendation', 'Behåll den godkända kundgruppen.', 'risk', 'Byggandet kan behöva göras om.',
    'alternativ', '["Behåll nuvarande","Välj en ny"]'::jsonb,
    'vid_ja', 'Nuvarande kundgrupp står fast.', 'vid_nej', 'Zeus väntar på besked om annan grupp.', 'kategori', 'riktning'));
  svar := zeus_projektledare_steg_390(a);
  if svar->>'lage' is distinct from 'vantar_agare' or (svar->>'agarbeslut_id')::uuid is distinct from affar
     or not exists (select 1 from zeus_arende where id = teknik and project_id = a
       and kalla = 'projektledare' and status = 'oppen')
     or not exists (select 1 from zeus_agarbeslut d where d.id = affar and d.project_id = a
       and d.beslutsklass = 'affar' and d.status = 'vantar' and d.svar is null)
     or zeus_projekt_mandat_tillater(a, 'publicera') then
    raise exception 'acceptansprov 3: A har inte kvar både tekniskt hinder och affärsbeslut: %', svar;
  end if;
  -- Ordningen i den riktiga sveparen styrs av förfallotid, sedan projekt-id.
  update zeus_projektledare_arbete_390
    set nasta_at = now() - case project_id when a then interval '2 minutes' else interval '1 minute' end
    where project_id in (a, b);
  if (select array_agg(project_id order by nasta_at, project_id) from zeus_projektledare_arbete_390
      where lage <> 'inaktiv' and nasta_at <= now()) is distinct from array[a, b] then
    raise exception 'acceptansprov 3: svepets kö ska bestå av två förfallna projekt med A först';
  end if;
end $a$;
commit;
