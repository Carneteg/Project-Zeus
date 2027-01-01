-- 540: projektledaren svarar på förslagspanelens fynd före ägaren. Kräver 450, 466, 485 och 499 i basen. Allt rullas tillbaka.
\set ON_ERROR_STOP on
begin;
create temp table fore540 on commit drop as
  select p.oid::regprocedure::text as fn, md5(pg_get_functiondef(p.oid)) as h, coalesce(p.proacl::text, '') as acl
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
create temp table ovrigt540 on commit drop as
  select c.oid::regclass::text as namn, coalesce(c.relacl::text, '') as acl, coalesce(c.reloptions::text, '') as opt,
         case when c.relkind = 'v' then md5(pg_get_viewdef(c.oid)) else '' end as def,
         (select string_agg(a.attname, ',' order by a.attnum) from pg_attribute a where a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped) as kol
    from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'v');
create temp table sviter540 (namn text, skede text, gron int, alla int) on commit drop;
create function pg_temp.sviter540(p text) returns void language plpgsql as $s$
declare n text;
begin
  foreach n in array array['produktforslag_431', 'produktforslag_433', 'forslagsprov_444', 'forslagsprov_klass_449',
      'forslagspanel_450', 'beslutsko_forslag_499', 'agarnotis_420', 'inget_fastnar_476'] loop
    if to_regprocedure('public.zeus_selftest_' || n || '()') is not null then
      execute format('insert into sviter540 select %L, %L, count(*) filter (where ok), count(*) from public.zeus_selftest_%s()', n, p, n);
    end if;
  end loop;
end $s$;
select pg_temp.sviter540('fore');
\ir ../../supabase/migrations/540_forslagspanel_pm.sql
select pg_temp.sviter540('efter');
update zeus_installningar set varde = 'true' where nyckel = 'forslagspanel.aktiv';
select pg_temp.sviter540('påslagen');
update zeus_installningar set varde = 'false' where nyckel = 'forslagspanel.aktiv';

do $prov$
declare v text; n int; d text; m record; st record;
begin
  -- Bara de namngivna källorna är bytta, med samma rättigheter.
  select string_agg(x.fn, ',' order by x.fn) into v from (
    select p.oid::regprocedure::text as fn, md5(pg_get_functiondef(p.oid)) as h, coalesce(p.proacl::text, '') as acl
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    except select fn, h, acl from fore540) x where x.fn !~ '_540\(';
  if v is distinct from 'zeus_produktforslag_skapa_431(uuid,jsonb),zeus_selftest_beslutsko_forslag_499()' then
    raise exception '540: ändrade %', v;
  end if;
  if exists (select 1 from ovrigt540 o join pg_class c on c.oid = o.namn::regclass
              where o.acl <> coalesce(c.relacl::text, '') or o.opt <> coalesce(c.reloptions::text, '')
                 or (o.def <> '' and o.def <> md5(pg_get_viewdef(c.oid)) and o.namn <> 'zeus_beslutsko')) then
    raise exception '540: en annan vy eller rättighet ändrades';
  end if;
  select string_agg(f.namn || ' ' || f.gron || '/' || f.alla || ' -> ' || e.gron || '/' || e.alla, ', ') into v
    from sviter540 f join sviter540 e on e.namn = f.namn and e.skede <> 'fore'
   where f.skede = 'fore' and (e.gron < f.gron or e.alla <> f.alla);
  if v is not null then raise exception '540: ett självtest blev sämre: %', v; end if;
  select count(*) into n from sviter540 where skede = 'fore' and gron = alla and alla > 0;
  if n < 4 then raise exception '540: bara % gröna sviter före', n; end if;

  -- Mutationer: varje försvagning ska fällas av självtestet.
  for m in select * from (values
      ('borja', 'zeus_forslagspanel_borja_540(uuid)', $a$(zeus_installning('forslagspanel.aktiv') #>> '{}') is distinct from 'true'$a$, 'false'),
      ('egen version', 'zeus_forslagspanel_borja_540(uuid)', $a$coalesce(current_setting('zeus.panelsvar_540', true), '') = '1'$a$, 'false'),
      ('råd till pm', 'zeus_forslagspanel_steg_540(uuid)', $a$x.allvar in ('stopp', 'viktig')$a$, 'true'),
      ('ägarens svar', 'zeus_forslagspanel_steg_540(uuid)', $a$if f.status <> 'forslag' then$a$, 'if false then'),
      ('avstängning', 'zeus_forslagspanel_steg_540(uuid)', $a$if (zeus_installning('forslagspanel.aktiv') #>> '{}') is distinct from 'true'$a$, 'if false'),
      ('alla fynd', 'zeus_forslagspanel_ta_emot_540(uuid)', $a$if jsonb_array_length(s -> 'svar') <> n
     or (select count(distinct e ->> 'nr') from jsonb_array_elements(s -> 'svar') e) <> n then$a$, 'if false then'),
      ('fält', 'zeus_forslagspanel_ta_emot_540(uuid)', $a$select v_bas || coalesce($a$, 'select coalesce('),
      ('en omgång', 'zeus_forslagspanel_ta_emot_540(uuid)', $a$'komplett', true$a$, $a$'komplett', false$a$),
      ('notisen', 'zeus_forslagspanel_slapp_540(uuid,text,text,uuid)', $a$if f.status = 'forslag' then$a$, 'if false then'),
      ('pm:s tid', 'zeus_forslagspanel_steg_540(uuid)', $a$elsif now() < v.senast_at then$a$, 'elsif true then'),
      ('nödstoppet', 'zeus_forslagspanel_steg_540(uuid)', $a$or (zeus_installning('nodstopp') #>> '{}') is distinct from 'false'$a$, ''),
      ('svepet tomt', 'zeus_forslagspanel_svep_540()', $a$where lage <> 'klar'$a$, 'where false'),
      ('frågetaket', 'zeus_forslagspanel_ta_emot_540(uuid)', $a$'fraga_agaren') > 3$a$, $a$'fraga_agaren') > 9$a$),
      ('oförändrat', 'zeus_forslagspanel_ta_emot_540(uuid)', $a$v_nytt is null or v_nytt = v_bas$a$, 'v_nytt is null'),
      ('kostnaden', 'zeus_forslagspanel_ta_emot_540(uuid)', $a$> greatest(f.kostnad_sek, zeus_byggplan_kvar(v.project_id))$a$, '> 1e9'),
      ('kommentaren', 'zeus_forslagspanel_pm_text_540(uuid,uuid[])', $a$zeus_forslag_kommentarer_494(f.project_id)$a$, 'null'),
      ('avbryt pm', 'zeus_forslagspanel_slapp_540(uuid,text,text,uuid)', $a$and status = 'pending'$a$, 'and false')) x(namn, fn, fore, efter) loop
    d := pg_get_functiondef(('public.' || m.fn)::regprocedure);
    if (length(d) - length(replace(d, m.fore, ''))) <> length(m.fore) then
      raise exception '540: mutationen % har inte exakt en träff', m.namn;
    end if;
    execute replace(d, m.fore, m.efter);
    select count(*) filter (where s.ok) as gron, count(*) as alla into st from zeus_selftest_forslagspanel_540() s;
    if st.gron = st.alla then raise exception '540: mutationen % fångades inte', m.namn; end if;
    execute d;
  end loop;
  select count(*) filter (where s.ok) into n from zeus_selftest_forslagspanel_540() s;
  if n <> 8 then raise exception '540: självtestet %/8 efter mutationerna', n; end if;
end $prov$;

-- Ett förslag som väntar när 540 tas bort når ägaren.
do $vantar$
declare pid uuid; fid uuid;
begin
  update zeus_installningar set varde = 'true' where nyckel in ('forslagspanel.aktiv', 'forslagspanel.skugga', 'produktforslag.aktiv');
  update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  insert into board_projects (name, thesis, status, phase, next_action)
  values ('Prov 540', 'Fixtur för prov 540. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov.') returning id into pid;
  perform set_config('request.jwt.claims', '', true);
  fid := zeus_produktforslag_skapa_431(pid, '{"vad": "En påhittad sida med lunchmenyer.", "for_vem": "Boende i byn.", "funktioner": ["Visa menyn."],
    "krav": [{"text": "Menyn visas.", "matt": "automatiskt prov"}], "farskhet": "Högst ett dygn gammal.",
    "alternativ": [{"text": "Ett utskick.", "skillnad": "Ingen sida.", "kalla": "overifierad", "datum": "2027-01-01"}],
    "antaganden": [{"text": "Menyn finns.", "kalla": "overifierad", "datum": "2027-01-01"}]}');
  if exists (select 1 from zeus_beslutsko where id = fid) then raise exception '540: förslaget väntade inte'; end if;
  -- Ett fel mitt i steget släpper förslaget genom svepet. Fälls också när svepets släpp är borta.
  declare steg text := pg_get_functiondef('zeus_forslagspanel_steg_540(uuid)'::regprocedure);
          svep text := pg_get_functiondef('zeus_forslagspanel_svep_540()'::regprocedure); ut jsonb;
  begin
    execute replace(steg, '  -- Samma ordning som 431', E'  raise exception ''provfel 540'';\n  -- Samma ordning som 431');
    execute replace(svep, 'perform zeus_forslagspanel_slapp_540(v_id, ''fel'', v_fel);', '');
    ut := zeus_forslagspanel_svep_540();
    if exists (select 1 from zeus_beslutsko where id = fid) then raise exception '540: mutationen utan släpp vid fel fångas inte'; end if;
    execute svep;
    ut := zeus_forslagspanel_svep_540();
    if ut ->> fid::text is distinct from 'fel' or not exists (select 1 from zeus_beslutsko where id = fid)
       or (select utfall || ':' || orsak from zeus_forslagspanel_vantan_540 where forslag_id = fid) <> 'fel:provfel 540' then
      raise exception '540: ett fel i steget släppte inte förslaget: %', ut;
    end if;
    execute steg;
  end;
  -- Ägaren bad om en ny version, som väntar när 540 tas bort.
  perform zeus_produktforslag_svara_431(fid, 'andra', 'Lägg till allergener.');
  fid := zeus_produktforslag_skapa_431(pid, (select zeus_forslagspanel_falt_540(fid)));
  if exists (select 1 from zeus_beslutsko where id = fid) then raise exception '540: andra versionen väntade inte'; end if;
  perform set_config('prov540.fid', fid::text, true);
end $vantar$;
\ir ../../supabase/rollback/540_forslagspanel_pm.sql
\ir ../../supabase/rollback/540_forslagspanel_pm.sql
do $ater$
begin
  if (select count(*) from zeus_beslutsko where id = current_setting('prov540.fid')::uuid) <> 1
     or (select count(*) from zeus_agarnotis where ref_id = current_setting('prov540.fid')::uuid) <> 1 then
    raise exception '540: förslaget som väntade nådde inte ägaren vid återställningen';
  end if;
  if exists ((select fn, h, acl from fore540 except select p.oid::regprocedure::text, md5(pg_get_functiondef(p.oid)), coalesce(p.proacl::text, '')
               from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f')
             union all (select p.oid::regprocedure::text, md5(pg_get_functiondef(p.oid)), coalesce(p.proacl::text, '')
               from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' except select fn, h, acl from fore540))
     or exists (select 1 from ovrigt540 o join pg_class c on c.oid = o.namn::regclass
              where o.acl <> coalesce(c.relacl::text, '') or o.opt <> coalesce(c.reloptions::text, '')
                 or (o.def <> '' and o.def <> md5(pg_get_viewdef(c.oid)))
                 or o.kol <> (select string_agg(a.attname, ',' order by a.attnum) from pg_attribute a where a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped))
     or exists (select 1 from zeus_installningar where nyckel in ('forslagspanel.aktiv', 'forslagspanel.max_minuter'))
     or to_regclass('public.zeus_forslagspanel_vantan_540') is not null then
    raise exception '540: återställningen gav inte före-läget';
  end if;
end $ater$;
rollback;
\echo 540 OK: självtest 8/8, inga sämre sviter, 18 mutationer, fel i svepet, väntande förslag släpps och exakt återställning
