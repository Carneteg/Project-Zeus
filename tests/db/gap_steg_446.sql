-- PG16, kastbar databas med 356 och 446. Byt bara självtesternas indata
-- och väntade orsak inom transaktionen. Validering, omplanering och 356:s
-- omförsök går genom ordinarie funktioner och triggrar.
\set ON_ERROR_STOP on
begin;
do $prov$
declare
  f text := pg_get_functiondef('public.zeus_selftest_plan_omforsok_356()'::regprocedure);
  o text := pg_get_functiondef('public.zeus_selftest_kallatkomst_250()'::regprocedure);
  mall jsonb := '{"titel":"Vatten","mal":"Visa badtemperatur","klart_nar":["klart"],"sokvagar":["index.html"],"uppskattad_sek":10}';
  delar jsonb;
  antal int;
  fel text;
begin
  -- Vatten v5. Tre giltiga delar följs av en fjärde utan steg.
  select jsonb_agg(mall || jsonb_build_object('nr',n,'gap_steg',case when n < 4 then n end) order by n)
    into delar from generate_series(1,4) n;
  f := replace(f, '''Byggplan föreslagen. Budget kvar.''',
       quote_literal('```json' || jsonb_build_object('motivering','Vatten v5','delar',delar)::text || '```'));
  f := replace(f,'svaret saknar ett JSON-block med planen','del 4 saknar giltigt gap_steg (ange ett positivt heltal)');
  f := replace(f,'svaret saknar ett JSON-block','del 4 saknar giltigt gap_steg');
  if strpos(f, 'Vatten v5') = 0 then raise exception '356:s fixtur har ändrats'; end if;
  execute f;
  select count(*), string_agg(test || ': ' || detalj, '; ') filter (where ok is not true)
    into antal,fel from zeus_selftest_plan_omforsok_356();
  if antal <> 11 or fel is not null then raise exception '356 (%): %', antal, fel; end if;
  -- 250 byter ut den väntande delen. Modellsvar utan steg ärver steg 3.
  o := replace(o,'    perform zeus_testhjalp_projekt_nycklar();',
$in$    v_plan := jsonb_set(jsonb_set(v_plan,'{delar,0,gap_steg}','3'),'{delar,1,gap_steg}','1');
    perform zeus_testhjalp_projekt_nycklar();$in$);
  o := replace(o, '    elsif r -> ''sokvagar'' <>',
$ut$    elsif r -> 'gap_steg' is distinct from '3'::jsonb then
      msg := '250 tappade steg 3';
    elsif r -> 'sokvagar' <>$ut$);
  if strpos(o,'250 tappade') = 0 or strpos(o,'{delar,0,gap_steg}') = 0 then
    raise exception '250:s fixtur har ändrats';
  end if;
  execute o;
  select count(*), string_agg(test || ': ' || detalj, '; ') filter (where ok is not true)
    into antal,fel from zeus_selftest_kallatkomst_250();
  if antal <> 15 or fel is not null then raise exception '250 (%): %', antal, fel; end if;
end $prov$;
rollback;

-- Om alla steg saknas krävs ändå steg från den gällande profilen.
begin;
create function pg_temp.profil446() returns void language plpgsql security definer
set search_path = public, pg_temp as $prov$
declare pid uuid;
begin
  insert into board_projects (name, thesis, status, phase)
    values ('Vatten 446', 'Regressionsprov för Vatten.', 'aktiv', 'Validering') returning id into pid;
  -- 427 utan baslinje. Den aktuella planens steg ska räcka som krav.
  perform set_config('zeus.byggorder_fn','1',true);
  insert into zeus_byggplaner(project_id,version,delar,total_sek,sha256,status,motivering,beslutad_at)
    values(pid,5,'[{"nr":1,"gap_steg":3}]',10,repeat('a',64),'godkand','Vatten v5 utan profil.',now());
  perform set_config('zeus.byggorder_fn','',true);
  begin
    perform zeus_gap_steg_446(pid,null,'[{"nr":1}]');
    raise exception 'föregångarens steg försvann utan baslinje';
  exception when raise_exception then
    if sqlerrm not like 'zeus_spärr: del 1 saknar giltigt gap_steg%' then raise; end if;
  end;
  insert into board_projects (name, thesis, status, phase)
    values ('Vatten med profil 446', 'Regressionsprov för Vatten.', 'aktiv', 'Validering') returning id into pid;
  perform set_config('zeus.forstaelse_fn','1',true);
  insert into zeus_malprofil(project_id,version,profil,gap,kalla)
    values(pid,1,'{}','[{"nr":3}]','agare');
  perform set_config('zeus.forstaelse_fn','',true);
  begin
    perform zeus_gap_steg_446(pid,null,'[{"nr":1}]');
    raise exception 'planen passerade helt utan steg';
  exception when raise_exception then
    if sqlerrm not like 'zeus_spärr: del 1 saknar giltigt gap_steg%' then raise; end if;
  end;
end $prov$;
revoke all on function pg_temp.profil446() from public;
grant execute on function pg_temp.profil446() to authenticator;
set local session authorization authenticator;
set local request.jwt.claims='{"role":"authenticated","email":"tobias.carneteg@gmail.com"}';
select pg_temp.profil446();
rollback;

begin;
do $prov$
declare
  o text := pg_get_functiondef('public.zeus_selftest_kallatkomst_250()'::regprocedure);
  f text;
begin
  -- En äldre godkänd plan får en profil först efter godkännandet.
  -- Fall 6 i 250 kör OMPLANERA och verifierar händelse, del och order.
  f := replace(o, '    -- 6. En omplanering',
$profil$    perform set_config('request.jwt.claims',owner_claims,true);
    perform set_config('zeus.forstaelse_fn','1',true);
    insert into zeus_malprofil(project_id,version,profil,gap,kalla)
      values(p,1,'{}','[{"nr":3}]','agare');
    perform set_config('zeus.forstaelse_fn','',true);
    perform set_config('request.jwt.claims','',true);
    if (zeus_startprofil_332(p)).id is null or not exists (
      select 1 from zeus_byggplaner b where b.id = pl and b.status = 'godkand'
        and not exists (select 1 from jsonb_array_elements(b.delar) del where del ? 'gap_steg')
    ) then raise exception '446: fel förutsättningar för äldre plan'; end if;
    -- 6. En omplanering$profil$);
  if f = o then raise exception '250:s profilfixtur saknas'; end if;
  execute f;
end $prov$;
create function pg_temp.omplanera446() returns void language plpgsql security definer
set search_path = public, pg_temp as $prov$
declare antal int; fel text;
begin
  select count(*), string_agg(test || ': ' || coalesce(detalj,'?'), '; ') filter (where ok is not true)
    into antal,fel from zeus_selftest_kallatkomst_250();
  if antal <> 15 or fel is not null then raise exception '250 med profil (%): %', antal, fel; end if;
end $prov$;
revoke all on function pg_temp.omplanera446() from public;
grant execute on function pg_temp.omplanera446() to authenticator;
set local session authorization authenticator;
select pg_temp.omplanera446();
rollback;
