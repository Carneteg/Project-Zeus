-- 253: ägarens riktiga väg till mandatet. zeus_mandat_satt anropas med session_user 'authenticator' och rollen
-- authenticated, som PostgREST (Kommandobryggan) gör, så att ägarens ersättning och återkallelse prövas som ägaren gör
-- dem; zeus_selftest_beslutsrouting_253 (prov 14) prövar i direkt SQL att falska ägarclaims nekas. Mönstret är 237:s
-- tests/db/projektimport_agare_237.sql. Rollen authenticator skapas av selftest.sh. Körs som superuser; allt rullas
-- tillbaka. Skriver "ägarens väg 253: n/n".
\set ON_ERROR_STOP 1
begin;
create temp table agare_253 (nr int, test text, ok boolean, detalj text) on commit drop;
grant insert on agare_253 to authenticated;
select set_config('request.jwt.claims',
  '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
create temp table fore_253 on commit drop as
  select (select max(id) from zeus_mandat where aterkallad_at is null) as mandat, (select count(*) from zeus_mandat_logg) as logg;
grant select on fore_253 to authenticated;
set local session authorization authenticator;
set local role authenticated;
do $$
declare
  m bigint := (select mandat from fore_253);
  r jsonb;
  r2 jsonb;
  fel text;
begin
  -- 1. Ägaren ersätter mandatet: det gamla återkallas, det nya gäller för merge men inte för edge_deploy, två loggrader.
  begin
    r := zeus_mandat_satt(jsonb_build_object('namn', 'Rutinmandat prov', 'atgarder', jsonb_build_array('merge', 'omstart'),
      'kontroller', jsonb_build_array('ci_gron_pa_exakt_head'), 'policy_version', 'prov 253',
      'beslut_ref', 'Självtest 253: ägaren ersätter mandatet', 'ersatter', m, 'motivering', 'Prov 253: ersätt'));
    insert into agare_253 values (1, 'ägaren ersätter mandatet genom PostgREST', (r ->> 'mandat_id') is not null
      and (r ->> 'aterkallat')::bigint = m, r::text);
  exception when others then
    insert into agare_253 values (1, 'ägaren ersätter mandatet genom PostgREST', false, sqlerrm);
  end;
  -- 2. Omfånget lista nekas också för ägaren.
  begin
    perform zeus_mandat_satt(jsonb_build_object('namn', 'Mandat för ett projekt', 'atgarder', jsonb_build_array('merge'),
      'omfang', 'lista', 'projekt_ids', jsonb_build_array(gen_random_uuid()), 'kontroller', jsonb_build_array('x'),
      'policy_version', 'prov 253', 'beslut_ref', 'Självtest 253: omfånget lista', 'motivering', 'Prov 253: lista'));
    insert into agare_253 values (2, 'omfånget lista nekas för ägaren', false, 'godtogs');
  exception when others then
    insert into agare_253 values (2, 'omfånget lista nekas för ägaren', sqlerrm like '%omfånget lista stöds inte%', sqlerrm);
  end;
  -- 3. Ägaren återkallar det nya mandatet.
  begin
    r2 := zeus_mandat_satt(jsonb_build_object('aterkalla', (r ->> 'mandat_id')::bigint, 'motivering', 'Prov 253: återkalla'));
    insert into agare_253 values (3, 'ägaren återkallar mandatet', (r2 ->> 'aterkallat')::bigint = (r ->> 'mandat_id')::bigint
      and r2 ->> 'mandat_id' is null, r2::text);
  exception when others then
    insert into agare_253 values (3, 'ägaren återkallar mandatet', false, sqlerrm);
  end;
end $$;
reset role;
reset session authorization;
do $$
declare
  f fore_253;
  n_ok int;
  fel text;
begin
  select * into f from fore_253;
  -- 4. Efteråt (som superuser): det gamla mandatet är återkallat, det nya är återkallat, ingen giltig merge kvar,
  --    och varje ändring gav en loggrad (ersätt = 2 rader, återkalla = 1).
  insert into agare_253 values (4, 'mandaten och loggen efter ägarens ändringar',
    (select aterkallad_at from zeus_mandat where id = f.mandat) is not null
    and zeus_mandat_aktivt('merge') is null
    and (select count(*) from zeus_mandat_logg) = f.logg + 3,
    'logg ' || (select count(*) from zeus_mandat_logg) - f.logg);
  select string_agg(test || ': ' || coalesce(detalj, ''), '; ') into fel from agare_253 where ok is not true;
  n_ok := (select count(*) from agare_253 where ok);
  if fel is not null or (select count(*) from agare_253) <> 4 then
    raise exception 'ägarens väg 253: %', coalesce(fel, 'fel antal prov');
  end if;
  raise notice 'ägarens väg 253: %/%', n_ok, (select count(*) from agare_253);
end $$;
rollback;
