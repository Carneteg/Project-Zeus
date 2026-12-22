-- 456, #1540 M1. Kör i en transaktion efter 425, 426, 427 och 440.
-- Behöriga interna anrop hämtar identiteten från projektet respektive ordern.
-- API-roller får inte skicka in ett eget val av projekt till läsarna.
-- 367:s långprov använder projekt 1:s egna utfall och nekar projekt 3:s markör.
-- Hashkedjan omfattar även 327, 330, 363, 424, 425, 427 och 440.
-- Kända varianter: före och efter 383/447, 461 och den driftsatta kedjan 464/472–474/383/496.
-- Vid sen installation efter 496 måste även dess interna återställningskällor skyddas.
-- Ingen okänd källa godtas; hela filen måste köras i en transaktion.
do $isolerat$
declare
  r record;
  f regprocedure;
  d text;
  i int;
  antal int := 0;
  lasare constant regprocedure := 'public.zeus_bygg_lardomar(uuid,integer,uuid)'::regprocedure;
  bas constant text := md5(pg_get_functiondef(lasare));
begin
  if to_regprocedure('public.zeus_selftest_teknisk_plan_426()') is null then
    raise exception '456 kräver 426';
  end if;
  if bas not in ('32bbd34c2b27142001d3883a255ef543','727f04fcac5854b53cecbc3745a6868f')
     or (select pg_get_userbyid(proowner) from pg_proc where oid = lasare) is distinct from 'postgres' then
    raise exception '456: okänd läsare eller ägare';
  end if;
  if public.zeus_byggplan_kalla_327() is not null then
    raise exception '456: ogiltig källa eller behörighet före installation';
  end if;
  for r in select * from (values
      ('public.zeus_byggplan_planeringsmal(uuid)', '682a42481d64ddaf141fd3dcfd89f997', 'e34b11dd1d49294909837c753956bfc6',
       array['Lärdomar från tidigare byggordrar (alla projekt)', 'zeus_bygg_lardomar(null, 5)'],
       array['Lärdomar från tidigare byggordrar (detta projekt)', 'public.zeus_bygg_lardomar(p.id, 5)']),
      ('public.zeus_stopp_omplanera_367(uuid)', 'a525589fd7e7e4c3399dd6b05db2b0d2', '43eba42e57106d863d48d412d9e47242',
       array['Lärdomar från tidigare byggordrar (alla projekt)', 'zeus_bygg_lardomar(null, 5)'],
       array['Lärdomar från tidigare byggordrar (detta projekt)', 'public.zeus_bygg_lardomar(o.project_id, 5)']),
      ('public.zeus_byggplan_kalla_327(jsonb)', '4e23f9276c4cb432c35cfd58e39b25d1', 'a5ccd0f2b2b1f0cbdf1ab33b5d6beda7',
       array['v ->> ''acl'' is distinct from ''{postgres=X/postgres,service_role=X/postgres}''', '682a42481d64ddaf141fd3dcfd89f997'],
       array['v ->> ''acl'' is distinct from ''{postgres=X/postgres}''', 'e34b11dd1d49294909837c753956bfc6']),
      ('public.zeus_byggplan_kalla_327(jsonb)', '52de19078d0bf309ed82a4f5a6c9e0bc', '79bb53679cd35590bed84ebdce07f7ab',
       array['v ->> ''acl'' is distinct from ''{postgres=X/postgres,service_role=X/postgres}''', '682a42481d64ddaf141fd3dcfd89f997'],
       array['v ->> ''acl'' is distinct from ''{postgres=X/postgres}''', 'e34b11dd1d49294909837c753956bfc6']),
      ('public.zeus_selftest_byggplan_repo_327()', 'fa57fcf509f826006d05e6904e490fb7', '52e412184436a55bcae31e8a897ae04c',
       array['682a42481d64ddaf141fd3dcfd89f997'],
       array['e34b11dd1d49294909837c753956bfc6']),
      ('public.zeus_selftest_kallrepo_import_330()', 'a8567a12fc75b6e9534bfffa25efba04', '59d2a89e05b745b27f36b8f5668abbac',
       array['4e23f9276c4cb432c35cfd58e39b25d1'],
       array['a5ccd0f2b2b1f0cbdf1ab33b5d6beda7']),
      ('public.zeus_selftest_kallrepo_import_330()', '624eacba63d3d714e7354411d413c76f', '808e2b6a9c078d99b10dc0150e117e93',
       array['52de19078d0bf309ed82a4f5a6c9e0bc'],
       array['79bb53679cd35590bed84ebdce07f7ab']),
      ('public.zeus_selftest_kritisk_planering_363()', 'bbc658103558ab4198e6450442147898', 'd5c94e34a3137495ced8e00eecd4035f',
       array['(''zeus_byggplan_planeringsmal(uuid)'', ''{postgres=X/postgres,service_role=X/postgres}'''],
       array['(''zeus_byggplan_planeringsmal(uuid)'', ''{postgres=X/postgres}''']),
      ('public.zeus_selftest_stoppad_omplanering_367()', 'd6965122a8549d9887d55c4f0de4fdc0', '980bdce8e7ea0b3d8379fd162b6fe70b',
       array['Lärdomar från tidigare byggordrar (alla projekt)', '\n- Underkänd (sjalvtest367-lardom). Regler: svara bara OK (KLASS:koda-stor) %'''],
       array['Lärdomar från tidigare byggordrar (detta projekt)', '\n- Underkänd: CI är röd i projektets repo (sjalvtest367-rod-ci).%''
              or t like ''%sjalvtest367-lardom%''']),
      ('public.zeus_selftest_tekniskt_stopp_424()', '5a783fb30c17968cafce02c0d53a12f0', '3932597182f2fb2cbe07d263b38f0aa0',
       array['d6965122a8549d9887d55c4f0de4fdc0'],
       array['980bdce8e7ea0b3d8379fd162b6fe70b']),
      ('public.zeus_selftest_omplanering_baslinje_427()', '114d0c0e5480c257367789a299001be2', 'cee393d7a967d8f923e2d292534bb063',
       array['Lärdomar från tidigare byggordrar (alla projekt)', 'a525589fd7e7e4c3399dd6b05db2b0d2', 'd6965122a8549d9887d55c4f0de4fdc0', '5a783fb30c17968cafce02c0d53a12f0'],
       array['Lärdomar från tidigare byggordrar (detta projekt)', '43eba42e57106d863d48d412d9e47242', '980bdce8e7ea0b3d8379fd162b6fe70b', '3932597182f2fb2cbe07d263b38f0aa0']),
      ('public.zeus_selftest_projektledare_agerar_425()', '3cf38c650af2f93a3429bcb243e31586', '34c87c84dd8e35488ac833debed3cc18',
       array['682a42481d64ddaf141fd3dcfd89f997', '52de19078d0bf309ed82a4f5a6c9e0bc', 'fa57fcf509f826006d05e6904e490fb7', '624eacba63d3d714e7354411d413c76f', '4e23f9276c4cb432c35cfd58e39b25d1', 'a8567a12fc75b6e9534bfffa25efba04'],
       array['e34b11dd1d49294909837c753956bfc6', '79bb53679cd35590bed84ebdce07f7ab', '52e412184436a55bcae31e8a897ae04c', '808e2b6a9c078d99b10dc0150e117e93', 'a5ccd0f2b2b1f0cbdf1ab33b5d6beda7', '59d2a89e05b745b27f36b8f5668abbac']),
      ('public.zeus_selftest_beslut_utfall_440()', '055426497d6b642aae5dfcd7e07f9793', 'c7caad966700f37d74ffe0e804855858',
       array['3cf38c650af2f93a3429bcb243e31586'],
       array['34c87c84dd8e35488ac833debed3cc18']),
      ('public.zeus_selftest_stoppad_omplanering_367()', '82d804c4382fab85ea07220541df51b1', 'f2d20da1655321e9984ba1444c48dd66',
       array['Lärdomar från tidigare byggordrar (alla projekt)', '\n- Underkänd (sjalvtest367-lardom). Regler: svara bara OK (KLASS:koda-stor) %'''],
       array['Lärdomar från tidigare byggordrar (detta projekt)', '\n- Underkänd: CI är röd i projektets repo (sjalvtest367-rod-ci).%''
              or t like ''%sjalvtest367-lardom%''']),
      ('public.zeus_selftest_tekniskt_stopp_424()', 'db906e8ace35a997f3d91397c1923917', 'd2f2d9f74049f40c0988b3e8f2603848',
       array['82d804c4382fab85ea07220541df51b1'],
       array['f2d20da1655321e9984ba1444c48dd66']),
      ('public.zeus_selftest_omplanering_baslinje_427()', 'ba2cbc0ad6c6613ce42b07a6d1d428ee', '2bac8417e2d4ea3be46d49e8ae70a7ff',
       array['Lärdomar från tidigare byggordrar (alla projekt)', 'a525589fd7e7e4c3399dd6b05db2b0d2', '82d804c4382fab85ea07220541df51b1', 'db906e8ace35a997f3d91397c1923917'],
       array['Lärdomar från tidigare byggordrar (detta projekt)', '43eba42e57106d863d48d412d9e47242', 'f2d20da1655321e9984ba1444c48dd66', 'd2f2d9f74049f40c0988b3e8f2603848']),
      ('public.zeus_selftest_projektledare_agerar_425()', 'fb034d18aef13beb0b2a07679e9d0c8e', '1dfe7bbaa2b63c56b22051f070492f89',
       array['682a42481d64ddaf141fd3dcfd89f997', '52de19078d0bf309ed82a4f5a6c9e0bc', 'fa57fcf509f826006d05e6904e490fb7', '624eacba63d3d714e7354411d413c76f', '4e23f9276c4cb432c35cfd58e39b25d1', 'a8567a12fc75b6e9534bfffa25efba04'],
       array['e34b11dd1d49294909837c753956bfc6', '79bb53679cd35590bed84ebdce07f7ab', '52e412184436a55bcae31e8a897ae04c', '808e2b6a9c078d99b10dc0150e117e93', 'a5ccd0f2b2b1f0cbdf1ab33b5d6beda7', '59d2a89e05b745b27f36b8f5668abbac']),
      ('public.zeus_selftest_beslut_utfall_440()', '0cbba83d21174ce7e033f0576dc6a95e', 'b9a5dd2e31d8edc12edf0f10b548f3b3',
       array['fb034d18aef13beb0b2a07679e9d0c8e'],
       array['1dfe7bbaa2b63c56b22051f070492f89']),
      ('public.zeus_selftest_stoppad_omplanering_367()', '479b3a1234925dacbdf3ac0fb686cfbf', '893b78d1c68b5b121a1818b9f6ead10a',
       array['Lärdomar från tidigare byggordrar (alla projekt)', '\n- Underkänd (sjalvtest367-lardom). Regler: svara bara OK (KLASS:koda-stor) %'''],
       array['Lärdomar från tidigare byggordrar (detta projekt)', '\n- Underkänd: CI är röd i projektets repo (sjalvtest367-rod-ci).%''
              or t like ''%sjalvtest367-lardom%''']),
      ('public.zeus_selftest_tekniskt_stopp_424()', 'f0b79f47fe46221c5a5b4722675c96b5', '69c75b66f8388b6438d7a02a47bef33e',
       array['479b3a1234925dacbdf3ac0fb686cfbf'],
       array['893b78d1c68b5b121a1818b9f6ead10a']),
      ('public.zeus_selftest_omplanering_baslinje_427()', 'f5dd587bf785875ff5a781f555e78493', '3619a8866e6de2b73cb9eba3661a0685',
       array['Lärdomar från tidigare byggordrar (alla projekt)', 'a525589fd7e7e4c3399dd6b05db2b0d2', '479b3a1234925dacbdf3ac0fb686cfbf', 'f0b79f47fe46221c5a5b4722675c96b5'],
       array['Lärdomar från tidigare byggordrar (detta projekt)', '43eba42e57106d863d48d412d9e47242', '893b78d1c68b5b121a1818b9f6ead10a', '69c75b66f8388b6438d7a02a47bef33e']),
      ('public.zeus_selftest_stoppad_omplanering_367()', '8d2e1ded164af780fd90b46917e5507e', 'ebd0e0baf6d42697ae4575d26a393771',
       array['Lärdomar från tidigare byggordrar (alla projekt)', '\n- Underkänd (sjalvtest367-lardom). Regler: svara bara OK (KLASS:koda-stor) %'''],
       array['Lärdomar från tidigare byggordrar (detta projekt)', '\n- Underkänd: CI är röd i projektets repo (sjalvtest367-rod-ci).%''
              or t like ''%sjalvtest367-lardom%''']),
      ('public.zeus_selftest_tekniskt_stopp_424()', '234f81c4d0e59340c5560dc09762e4d3', 'b894d32bcb379c46f7ab44908b9358a1',
       array['8d2e1ded164af780fd90b46917e5507e'],
       array['ebd0e0baf6d42697ae4575d26a393771']),
      ('public.zeus_selftest_omplanering_baslinje_427()', '728acb67b92f417348b99fbdfa3ee104', '2ed5f53ba6534e40cebe2c88c6fd3a38',
       array['Lärdomar från tidigare byggordrar (alla projekt)', 'a525589fd7e7e4c3399dd6b05db2b0d2', '8d2e1ded164af780fd90b46917e5507e', '234f81c4d0e59340c5560dc09762e4d3'],
       array['Lärdomar från tidigare byggordrar (detta projekt)', '43eba42e57106d863d48d412d9e47242', 'ebd0e0baf6d42697ae4575d26a393771', 'b894d32bcb379c46f7ab44908b9358a1'])
  ) as steg(namn, fore, efter, gammal, ny)
  loop
    f := to_regprocedure(r.namn);
    d := pg_get_functiondef(f);
    -- Efter den säkra återställningen ligger hela anropskedjan kvar.
    if bas = '727f04fcac5854b53cecbc3745a6868f' then
      if md5(d) is distinct from r.efter then continue; end if;
    elsif md5(d) is distinct from r.fore then continue;
    end if;
    if (select pg_get_userbyid(proowner) from pg_proc where oid = f) is distinct from 'postgres' then
      raise exception '456: oväntad ägare för %', f;
    end if;
    antal := antal + 1;
    if md5(d) = r.efter then continue; end if;
    for i in 1..cardinality(r.gammal) loop
      d := replace(d, r.gammal[i], r.ny[i]);
    end loop;
    execute d;
    if md5(pg_get_functiondef(f)) is distinct from r.efter then
      raise exception '456: oväntat resultat för %', f;
    end if;
  end loop;
  if antal <> 11 then raise exception '456: okänd källa, % av 11 funktioner stämde', antal; end if;
  -- 496 sparar definitionerna före sitt eget byte. En senare återställning av 496
  -- får inte återgå till globala lärdomar eller gamla kontrollsummor.
  -- Endast de tre exakt kända posterna uppdateras; lägets källa ändras inte.
  if to_regclass('public.zeus_kalla_496') is not null then
    -- 496:s återställare exekverar dessa lagrade källor. Tillåt inte en tabell
    -- där API-roller kan läsa eller ändra dem, ens med kolumnvisa grants.
    if not exists (select 1 from pg_class c
        where c.oid='public.zeus_kalla_496'::regclass
          and c.relkind='r' and c.relrowsecurity
          and pg_get_userbyid(c.relowner)='postgres')
       or exists (select 1 from unnest(array['anon','authenticated','service_role']) x(roll)
          where has_table_privilege(x.roll,'public.zeus_kalla_496','SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')
             or has_any_column_privilege(x.roll,'public.zeus_kalla_496','SELECT,INSERT,UPDATE,REFERENCES')) then
      raise exception '456: okänd ägare eller behörighet för återställningstabell 496';
    end if;
    if (select count(*) from public.zeus_kalla_496) <> 4
       or not exists (select 1 from public.zeus_kalla_496 k
         where k.fn='zeus_projektens_lage()'
           and md5(k.fore)='d79a4ad3f8b41ad16434ff3592b1ce26'
           and k.efter='318b93838868332968c67a4bc7e87af6'
           and md5(pg_get_functiondef(('public.'||k.fn)::regprocedure))=k.efter) then
      raise exception '456: okänd återställningskedja 496';
    end if;
    for r in select * from (values
      ('zeus_selftest_stoppad_omplanering_367()', '479b3a1234925dacbdf3ac0fb686cfbf', '893b78d1c68b5b121a1818b9f6ead10a', '8d2e1ded164af780fd90b46917e5507e', 'ebd0e0baf6d42697ae4575d26a393771',
       array['Lärdomar från tidigare byggordrar (alla projekt)', '\n- Underkänd (sjalvtest367-lardom). Regler: svara bara OK (KLASS:koda-stor) %'''],
       array['Lärdomar från tidigare byggordrar (detta projekt)', '\n- Underkänd: CI är röd i projektets repo (sjalvtest367-rod-ci).%''
              or t like ''%sjalvtest367-lardom%''']),
      ('zeus_selftest_tekniskt_stopp_424()', 'f0b79f47fe46221c5a5b4722675c96b5', '69c75b66f8388b6438d7a02a47bef33e', '234f81c4d0e59340c5560dc09762e4d3', 'b894d32bcb379c46f7ab44908b9358a1',
       array['479b3a1234925dacbdf3ac0fb686cfbf'],
       array['893b78d1c68b5b121a1818b9f6ead10a']),
      ('zeus_selftest_omplanering_baslinje_427()', 'f5dd587bf785875ff5a781f555e78493', '3619a8866e6de2b73cb9eba3661a0685', '728acb67b92f417348b99fbdfa3ee104', '2ed5f53ba6534e40cebe2c88c6fd3a38',
       array['Lärdomar från tidigare byggordrar (alla projekt)', 'a525589fd7e7e4c3399dd6b05db2b0d2', '479b3a1234925dacbdf3ac0fb686cfbf', 'f0b79f47fe46221c5a5b4722675c96b5'],
       array['Lärdomar från tidigare byggordrar (detta projekt)', '43eba42e57106d863d48d412d9e47242', '893b78d1c68b5b121a1818b9f6ead10a', '69c75b66f8388b6438d7a02a47bef33e'])
    ) as steg(fn, fore_gammal, fore_ny, efter_gammal, efter_ny, gammal, ny)
    loop
      select k.fore into d from public.zeus_kalla_496 k where k.fn=r.fn
        and k.efter=case when bas='32bbd34c2b27142001d3883a255ef543'
                        then r.efter_gammal else r.efter_ny end;
      if md5(d) is distinct from (case when bas='32bbd34c2b27142001d3883a255ef543'
                                      then r.fore_gammal else r.fore_ny end)
         or md5(pg_get_functiondef(('public.'||r.fn)::regprocedure)) is distinct from r.efter_ny then
        raise exception '456: okänd återställningskälla 496 för %', r.fn;
      end if;
      if bas='32bbd34c2b27142001d3883a255ef543' then
        for i in 1..cardinality(r.gammal) loop
          d := replace(d, r.gammal[i], r.ny[i]);
        end loop;
        if md5(d) is distinct from r.fore_ny then
          raise exception '456: fel återställningskälla 496 för %', r.fn;
        end if;
        update public.zeus_kalla_496 k set fore=d, efter=r.efter_ny where k.fn=r.fn;
        if not found then raise exception '456: saknad återställningskälla 496 för %', r.fn; end if;
      end if;
    end loop;
  end if;
end $isolerat$;
-- Inget globalt urval. Endast en order vars plan tillhör samma projekt.
CREATE OR REPLACE FUNCTION public.zeus_bygg_lardomar(p_projekt uuid, p_antal integer DEFAULT 3, p_utom uuid DEFAULT NULL::uuid)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select string_agg('- ' || left(x.utfall, 300), E'\n')
  from (select o.utfall from public.zeus_byggorder o join public.zeus_byggplaner b on b.id = o.plan_id and b.project_id = o.project_id
         where o.status in ('underkand', 'stoppad') and o.utfall is not null
           and o.utfall not like 'Planen ersattes%' and o.utfall not like 'Ägaren avfärdade%'
           and o.id is distinct from p_utom
           and o.project_id = p_projekt
         order by o.uppdaterad_at desc, o.id desc limit least(5, greatest(p_antal, 0))) x
$function$;
revoke all on function public.zeus_bygg_lardomar(uuid,integer,uuid),
  public.zeus_byggplan_planeringsmal(uuid) from public, anon, authenticated, service_role;

create or replace function public.zeus_selftest_projektlardomar_456()
returns table(test text, ok boolean, detalj text)
language sql stable set search_path = public, pg_temp as $fn$
  select 'Null ger inga lärdomar', public.zeus_bygg_lardomar(null,5) is null, '456'
  union all
  select 'Intern läsare med anroparens rättigheter', not p.prosecdef and
    md5(pg_get_functiondef(p.oid)) = '9817acc3bc327ce9edb814354ac07434', '456'
    from pg_proc p where p.oid='public.zeus_bygg_lardomar(uuid,integer,uuid)'::regprocedure
  union all
  select 'Plan och omplanering använder eget projekt',
    public.zeus_byggplan_kalla_327() is null
    and md5(pg_get_functiondef('public.zeus_stopp_omplanera_367(uuid)'::regprocedure))='43eba42e57106d863d48d412d9e47242', '425/427'
  union all
  select 'Inga direkta API-anrop', not exists (
    select from unnest(array['anon','authenticated','service_role']) r
    cross join unnest(array['public.zeus_bygg_lardomar(uuid,integer,uuid)',
      'public.zeus_byggplan_planeringsmal(uuid)','public.zeus_stopp_omplanera_367(uuid)',
      'public.zeus_selftest_projektlardomar_456()']) f where has_function_privilege(r,f,'EXECUTE')
  ), '456'
$fn$;
revoke all on function public.zeus_selftest_projektlardomar_456() from public, anon, authenticated, service_role;
do $prov$
begin
  if (select count(*) from public.zeus_selftest_projektlardomar_456() where ok) <> 4 then
    raise exception '456: självtestet är inte 4/4';
  end if;
  if to_regprocedure('public.zeus_selftest_lage_fraga_496()') is not null then
    if (select count(*) from public.zeus_selftest_lage_fraga_496() where ok is true) <> 8 then
      raise exception '456: 496:s självtest är inte 8/8';
    end if;
  end if;
end $prov$;
