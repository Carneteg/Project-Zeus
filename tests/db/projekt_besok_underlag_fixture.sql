-- Fortsättning på det körda 376-provet. Dess första besöks-ID kommer från 376:s riktiga bedömning.
-- Endast 376-provets särskilda klon får behålla fixturen medan två nya läsprocesser startar.
do $prov$
declare
  p uuid;
  andra uuid;
  plan uuid;
  ord uuid;
  lankt bigint;
  omarkt bigint;
  nummer integer;
  adress constant text := 'https://zeus-driftlik376.vercel.app';
  svar jsonb;
  nyckel text;
begin
  if current_database() !~ '^zeus_selftest(_[a-zA-Z0-9_]+)?_lk376d_[0-9]+$' then
    raise exception 'Rapportfixturen kräver en kastbar lk376d-klon.';
  end if;
  select project_id into strict p from public.zeus_projektbyggen where slug = 'driftlik376';
  select order_id, besok_id into strict ord, lankt from public.zeus_projekt_leveranskvitton
   where project_id = p and status = 'klar' and besok_id is not null;
  select plan_id into strict plan from public.zeus_byggorder where id = ord;
  select min(id) into omarkt from public.zeus_projekt_besok where project_id = p and id <> lankt;
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  insert into public.board_projects(name, thesis, status, phase, next_action, slug)
    values ('Andra 376', 'Isolering', 'aktiv', 'Validering', 'Urvalsprov', 'andra376') returning id into andra;
  perform set_config('request.jwt.claims', '', true);
  insert into public.zeus_projektbyggen(project_id, slug) values (andra, 'andra376');

  for nummer in 2..5 loop
    perform set_config('zeus.byggorder_fn','1',true);
    insert into public.zeus_byggorder(plan_id,project_id,del_nr,titel,mal,klart_nar,sokvagar,budget_sek,status,head_sha,pr_nummer)
      values (plan,p,nummer,'Mätprov','Prova avgränsat urval',array['x'],array['index.html'],10,'granskas',repeat('1a',20),nummer+5)
      returning id into ord;
    update public.zeus_byggorder set status='godkand' where id=ord;
    perform set_config('zeus.byggorder_fn','',true);
    if nummer < 4 then
      perform set_config('request.jwt.claims','{"role":"service_role"}',true);
      svar := public.zeus_projekt_publicerad_moln(ord,repeat('2b',20),md5(ord::text)||'00000000','klar',adress);
      nyckel := svar->>'nyckel';
      perform public.zeus_projekt_webblasarprov_moln(ord,adress,true,1,array['20 öre']);
      -- Fixturesidvisning med äkta kvittonyckel. 376 ska själv välja den och sätta besok_id.
      perform set_config('zeus.besok_fn','1',true);
      insert into public.zeus_projekt_besok(project_id,typ,sokvag,utm,besokare,created_at)
        values (p,'sidvisning','/',jsonb_build_object('source','zeus-leveranskvitto','content',nyckel),repeat('c',64),clock_timestamp());
      perform set_config('zeus.besok_fn','',true);
      svar := public.zeus_projekt_leveranskvitto_prova(ord);
      if svar->>'status' is distinct from 'klar' then raise exception '376 valde inte provets besöksrad: %',svar->'saknas'; end if;
      perform set_config('request.jwt.claims','',true);
    else
      -- Avsiktligt felaktiga källrelationer, endast i den kastbara klonen.
      -- En dubbel referens till teknikbesöket och ett främmande projekts referens till en omärkt rad.
      perform set_config('zeus.leveranskvitto_fn','1',true);
      insert into public.zeus_projekt_leveranskvitton(order_id,project_id,nyckel,mergad_sha,adress,besok_id)
        values(ord,case when nummer=4 then p else andra end,'lk-'||left(md5(ord::text),16),repeat('c',40),adress,
               case when nummer=4 then lankt else omarkt end);
      perform set_config('zeus.leveranskvitto_fn','',true);
    end if;
  end loop;

  -- Historiskt gränsfall: öppet från och slutet till. En kopierad markör och köpklick är separata händelser.
  perform set_config('zeus.besok_fn','1',true);
  insert into public.zeus_projekt_besok(project_id,typ,sokvag,utm,besokare,created_at)
    select p,'sidvisning','/',jsonb_build_object('source','zeus-leveranskvitto','content',nyckel),repeat('d',64),tid
      from unnest(array['2001-01-01 00:00Z'::timestamptz, '2001-01-02 00:00Z', '2001-01-02 00:00:00.000001Z']) as tid;
  insert into public.zeus_projekt_besok(project_id,typ,sokvag,klick_id,besokare,created_at)
    values (p,'kopklick','/','syntetiskt-klick',repeat('d',64),'2001-01-02 00:00Z');
  perform set_config('zeus.besok_fn','',true);
end $prov$;
commit;
