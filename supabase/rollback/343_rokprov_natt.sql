-- Återställning av 343: cronjobben, de tre triggrarna, de nio ersatta källorna (exakt tillbaka, md5 kontrollerad),
-- hälsoregeln, drivaren, svepet, vyn, tabellen, självtestet, inställningarna och de fasta raderna.
--
-- Körs före 341:s återställning: 341:s tar bort zeus_halsa_fynd med flera, och 339:s kontrollerar zeus_stoppvakt och
-- zeus_moln_nasta_bygge.
-- Finns 341:s funktioner inte längre hoppas de över här.
--
-- De fasta raderna:
--   * Har sandlådan aldrig använts (ingen plan, order, molnkörning, infra eller projektbygge) tas projektet, idén,
--     mandatet, det avbrutna systemkarteuppdraget och stoppförslagens markeringar bort: exakt läget före 343.
--     Mandat och projektbyggen tas annars aldrig bort; vakttriggrarna stängs av för just de raderna (som 315:s
--     återställning gör för molnkörningarna).
--   * Har sandlådan använts står raderna kvar som historik (planer, ordrar, uppdrag och kostnader pekar på projektet).
--     Öppna ordrar stoppas, planen ersätts och projektet avvecklas (status dödad), så att inget byggs vidare. Repot
--     zeus-projekt/rokprov-sandlada och Vercel-projektet rörs inte härifrån.
--   * Mingles rad i zeus_projektbyggen tas bort om den är orörd sedan 343 (samma adress och text, inget bygge).
-- Nätternas rader (zeus_rokprov) försvinner med tabellen. Öppna ärenden från rökprovet och hälsoregeln stängs.
-- En inställning som ägaren har ändrat står kvar. En andra körning ändrar ingenting.

-- ================================================================ kontroll överst, innan något ändras
do $kontroll343r$
declare
  r record;
  v text;
begin
  for r in select * from (values
      ('zeus_nasta_plan_hinder(uuid)', 'fa0ea3a99b3deb257c81ed9cf878411c', 'ea1bf7abaa1b8ea57a1211035ed16bcb'),
      ('zeus_stoppvakt()', 'b5c6150bc7c662fe73ad89473dfcf60c', 'cf4a3a682a3c029d9b0eed4be5b6df3d'),
      ('zeus_projekt_dispatch()', 'f8515dd58b4d7cdd59ecc24f5e9cceff', '20ae529d987c69022ca80652abd2b48f'),
      ('zeus_projekt_komponent_dispatch()', 'aaf57803828c2d4cd4772d1f7ad17ea0', '4b7e9cd2e22d771e61b1a61d0e7af168'),
      ('zeus_halsa_regelnamn()', '0abe3159fb889aa24e8f4838c2d25b1d', '71d0b5f5dccce6c6332bc52212c7420b'),
      ('zeus_halsa_rubrik(text)', 'a1df7be40087a3026ae89a3dba4da2a3', '312bf6fab58de3bcd4263a97e96d7711'),
      ('zeus_halsa_fynd(timestamp with time zone)', '402e4e8d5ab2f34a4f0bf27596f3b979', 'beca5dc06516fd77e982a03d0e2681d4'),
      ('zeus_selftest_halsa_341()', 'ce6450f4cf502ed140e66234dfd45e20', '8b7873bd9cfc6829c474da292aa47ab7'),
      ('zeus_moln_nasta_bygge()', '8c84f95fa90d6a5b9e962466565100f7', '6a8c7d05d062e8435ca45123d1c559d7')) x(fn, fore, efter) loop
    continue when to_regprocedure('public.' || r.fn) is null;
    v := md5(pg_get_functiondef(to_regprocedure('public.' || r.fn)));
    if v is distinct from r.fore and v is distinct from r.efter then
      raise exception 'zeus_spärr: återställning 343: % har en okänd källtext (md5 %). Ingenting ändrat.', r.fn, v;
    end if;
  end loop;
end $kontroll343r$;

-- ================================================================ cron först, så att inget körs mellan stegen
do $cron343r$
begin
  if to_regprocedure('cron.unschedule(text)') is not null and to_regclass('cron.job') is not null then
    if exists (select 1 from cron.job where jobname = 'zeus-rokprov-start') then
      perform cron.unschedule('zeus-rokprov-start');
    end if;
    if exists (select 1 from cron.job where jobname = 'zeus-rokprov-svep') then
      perform cron.unschedule('zeus-rokprov-svep');
    end if;
  end if;
end $cron343r$;

-- ================================================================ sandlådan stängs medan funktionerna finns kvar
do $stang343r$
declare
  v_projekt constant uuid := 'c0a80343-7f3b-4d2e-9b1a-343000000001';
begin
  perform set_config('zeus.rokprov_prov_projekt', '', true);
  if to_regprocedure('zeus_rokprov_stang(uuid,text)') is not null and exists (select 1 from board_projects where id = v_projekt) then
    perform zeus_rokprov_stang(v_projekt, '343 återställs');
  end if;
end $stang343r$;

drop trigger if exists zeus_vaxel_zzz_rokprov_tak on zeus_vaxel_log;
drop trigger if exists zeus_agarbeslut_q_rokprov_343 on zeus_agarbeslut;
drop trigger if exists zeus_moln_zz_rokprov_tak on zeus_moln_korningar;

-- ================================================================ de ersatta källorna tillbaka (samma byten, åt andra hållet)
do $ersatt343r$
declare
  r record;
  d text;
  n text;
  i int;
begin
  for r in select * from (values
      ('zeus_nasta_plan_hinder(uuid)', 'fa0ea3a99b3deb257c81ed9cf878411c', 'ea1bf7abaa1b8ea57a1211035ed16bcb',
       array[E'begin\n  if coalesce((zeus_installning(''nodstopp'') #>> ''{}'')::boolean, false) then\n    return ''vantar: nödstoppet är på'';'],
       array[E'begin\n  if p_projekt = zeus_rokprov_projekt() then\n    return ''vantar: rökprovets sandlåda planeras av rökprovet (343)'';\n  end if;\n  if coalesce((zeus_installning(''nodstopp'') #>> ''{}'')::boolean, false) then\n    return ''vantar: nödstoppet är på'';']),
      ('zeus_stoppvakt()', 'b5c6150bc7c662fe73ad89473dfcf60c', 'cf4a3a682a3c029d9b0eed4be5b6df3d',
       array[E'       and not zeus_projekt_pausar(bp.id)  -- 210: pausas vid säkert checkpoint\n       and not exists (select 1 from agent_tasks x where x.id = o.task_id and x.i_felko)\n',
             E'       and not zeus_projekt_pausar(bp.id)  -- 210\n'],
       array[E'       and not zeus_projekt_pausar(bp.id)  -- 210: pausas vid säkert checkpoint\n       and bp.id is distinct from zeus_rokprov_projekt()  -- 343: rökprovets hälsoregel prövar sandlådan\n       and not exists (select 1 from agent_tasks x where x.id = o.task_id and x.i_felko)\n',
             E'       and not zeus_projekt_pausar(bp.id)  -- 210\n       and bp.id is distinct from zeus_rokprov_projekt()  -- 343: rökprovets hälsoregel prövar sandlådan\n']),
      ('zeus_projekt_dispatch()', 'f8515dd58b4d7cdd59ecc24f5e9cceff', '20ae529d987c69022ca80652abd2b48f',
       array[E'where bp.status = ''aktiv''\n            and not zeus_projekt_pausar(b.project_id) loop'],
       array[E'where bp.status = ''aktiv''\n            and not exists (select 1 from zeus_projekt_infra i where i.project_id = b.project_id and i.importerad)  -- 343: ett importerat repo byggs med byggordrar (240), aldrig som projektuppdrag\n            and not zeus_projekt_pausar(b.project_id) loop']),
      ('zeus_projekt_komponent_dispatch()', 'aaf57803828c2d4cd4772d1f7ad17ea0', '4b7e9cd2e22d771e61b1a61d0e7af168',
       array[E'where bp.status = ''aktiv'' and b.status <> ''vantar'' loop'],
       array[E'where bp.status = ''aktiv'' and b.status <> ''vantar''\n            and not exists (select 1 from zeus_projekt_infra i where i.project_id = b.project_id and i.importerad)  -- 343: ett importerat repo byggs med byggordrar (240), aldrig som projektuppdrag\n           loop']),
      ('zeus_halsa_regelnamn()', '0abe3159fb889aa24e8f4838c2d25b1d', '71d0b5f5dccce6c6332bc52212c7420b',
       array[E'''ja'', ''arende'']'],
       array[E'''ja'', ''arende'', ''rokprov'']']),
      ('zeus_halsa_rubrik(text)', 'a1df7be40087a3026ae89a3dba4da2a3', '312bf6fab58de3bcd4263a97e96d7711',
       array[E'    when ''arende'' then ''Ärenden som ingen läser''\n'],
       array[E'    when ''arende'' then ''Ärenden som ingen läser''\n    when ''rokprov'' then ''Nattens rökprov''\n']),
      ('zeus_halsa_fynd(timestamp with time zone)', '402e4e8d5ab2f34a4f0bf27596f3b979', 'beca5dc06516fd77e982a03d0e2681d4',
       array[E'        when ''arende'' then (select coalesce(jsonb_agg(to_jsonb(r)), ''[]''::jsonb) from zeus_halsa_regel_arende(p_nu) r)\n'],
       array[E'        when ''arende'' then (select coalesce(jsonb_agg(to_jsonb(r)), ''[]''::jsonb) from zeus_halsa_regel_arende(p_nu) r)\n        when ''rokprov'' then (select coalesce(jsonb_agg(to_jsonb(r)), ''[]''::jsonb) from zeus_halsa_regel_rokprov(p_nu) r)\n']),
      ('zeus_selftest_halsa_341()', 'ce6450f4cf502ed140e66234dfd45e20', '8b7873bd9cfc6829c474da292aa47ab7',
       array[E'cardinality(zeus_halsa_regelnamn()) <> 7 then\n      fel[1] := ''reglerna är inte sju'';'],
       array[E'cardinality(zeus_halsa_regelnamn()) <> 8 then\n      fel[1] := ''reglerna är inte åtta (sju i 341 och rokprov i 343)'';']),
      ('zeus_moln_nasta_bygge()', '8c84f95fa90d6a5b9e962466565100f7', '6a8c7d05d062e8435ca45123d1c559d7',
       array[E'         or zeus_byggplan_beroenden_angivna_339(pl.delar))\n'],
       array[E'         or zeus_byggplan_beroenden_angivna_339(pl.delar))\n    -- 343: en order i rökprovets sandlåda väljs bara när körningen ryms i nattens tak; utan villkoret skulle\n    -- insert-triggern zeus_moln_zz_rokprov_tak kasta och stoppa hela svepet (zeus_parallelbygge_fyll).\n    and zeus_rokprov_moln_hinder(o.project_id, o.id) is null\n'])
    ) x(fn, fore, efter, fran, till) loop
    continue when to_regprocedure('public.' || r.fn) is null;
    d := pg_get_functiondef(to_regprocedure('public.' || r.fn));
    continue when md5(d) = r.fore;
    if md5(d) <> r.efter then
      raise exception 'zeus_spärr: återställning 343: % har en okänd källtext (md5 %)', r.fn, md5(d);
    end if;
    n := d;
    for i in reverse cardinality(r.till) .. 1 loop
      if length(n) - length(replace(n, r.till[i], '')) <> length(r.till[i]) then
        raise exception 'zeus_spärr: återställning 343: textbit % finns inte exakt en gång i %', i, r.fn;
      end if;
      n := replace(n, r.till[i], r.fran[i]);
    end loop;
    if md5(n) <> r.fore then
      raise exception 'zeus_spärr: återställning 343: % får inte den ursprungliga källtexten (md5 %)', r.fn, md5(n);
    end if;
    execute n;
    if md5(pg_get_functiondef(to_regprocedure('public.' || r.fn))) <> r.fore then
      raise exception 'zeus_spärr: återställning 343: % blev inte den ursprungliga källtexten', r.fn;
    end if;
  end loop;
end $ersatt343r$;

-- ================================================================ öppna ärenden stängs: ingen följer upp dem annars
update zeus_arende
   set status = 'stangd', stangd_at = now(), uppdaterad_at = now(),
       utfall = '343 återställd: rökprovet följer inte längre upp ärendet.'
 where status in ('oppen', 'pagar')
   and (kalla = 'rokprov' or (kalla = 'halsa' and signatur like 'halsa:rokprov:%'));

-- ================================================================ funktionerna, vyn och tabellen
drop function if exists zeus_selftest_rokprov_343();
drop view if exists zeus_rokprov_lage;
drop function if exists zeus_halsa_regel_rokprov(timestamptz);
drop function if exists zeus_rokprov_svep(timestamptz);
drop function if exists zeus_rokprov_starta(timestamptz);
drop function if exists zeus_rokprov_fraga_dampa_343();
drop function if exists zeus_rokprov_tak_guard_343();
drop function if exists zeus_rokprov_moln_tak_guard_343();
drop function if exists zeus_rokprov_moln_hinder(uuid, uuid);
drop function if exists zeus_rokprov_moln_hinder(uuid);  -- signaturen före rättningen av taket (cf7a835b)
drop function if exists zeus_rokprov_stang(uuid, text);
drop function if exists zeus_rokprov_nadd(uuid);
drop function if exists zeus_rokprov_hinder(uuid);
drop function if exists zeus_rokprov_natt_kostnad(date, uuid);
drop function if exists zeus_rokprov_ar_uppdrag(uuid, uuid);
drop function if exists zeus_rokprov_sluttid(date);
drop function if exists zeus_rokprov_steg_nr(text);
drop function if exists zeus_rokprov_projekt();
drop table if exists zeus_rokprov;

-- ================================================================ de fasta raderna
do $rader343r$
declare
  v_projekt constant uuid := 'c0a80343-7f3b-4d2e-9b1a-343000000001';
  v_ide constant uuid := 'c0a80343-7f3b-4d2e-9b1a-343000000002';
  v_anvand boolean;
  v_mingle uuid;
begin
  if exists (select 1 from board_projects where id = v_projekt) then
    v_anvand := exists (select 1 from zeus_byggplaner where project_id = v_projekt)
             or exists (select 1 from zeus_byggorder where project_id = v_projekt)
             or exists (select 1 from zeus_projekt_infra where project_id = v_projekt)
             or exists (select 1 from zeus_projektbyggen where project_id = v_projekt)
             or exists (select 1 from agent_tasks where (projekt_id = v_projekt or board_project_id = v_projekt))
             or exists (select 1 from zeus_agarbeslut where project_id = v_projekt)
             or exists (select 1 from zeus_arende where project_id = v_projekt);
    if v_anvand then
      update board_projects
         set status = 'dödad', phase = 'Avvecklat',
             next_action = '343 återställd: rökprovets sandlåda är avvecklad. Raderna står kvar som historik.'
       where id = v_projekt and status <> 'dödad';
      raise notice '343 återställd: sandlådan har använts; projektet är avvecklat och raderna står kvar.';
    else
      delete from zeus_stoppforslag_logg where project_id = v_projekt and request_id is null;
      delete from agent_tasks
       where source = 'systemkarta' and goal like '%[SYSTEMKARTA] ' || v_projekt::text || '%' and status = 'cancelled'
         and felko_orsak = 'Rökprovets sandlåda behöver ingen systemkarta (343).';
      alter table zeus_projektmandat disable trigger zeus_ide_guard;
      delete from zeus_projektmandat where project_id = v_projekt and ide_id = v_ide and kalla = 'import';
      alter table zeus_projektmandat enable trigger zeus_ide_guard;
      perform set_config('zeus.ide_radera', '1', true);
      delete from zeus_ideer where id = v_ide and project_id = v_projekt;
      perform set_config('zeus.ide_radera', '', true);
      delete from board_projects where id = v_projekt and slug = 'rokprov-sandlada';
    end if;
  end if;
  -- Mingle: bara raden som 343 lade, orörd.
  select b.project_id into v_mingle from zeus_projektbyggen b join board_projects p on p.id = b.project_id
   where p.slug = 'mingle' and b.slug = 'mingle' and b.url = 'https://minglemingle.se/' and b.status = 'vantar'
     and b.vercel_projekt is null and b.senaste_commit is null and b.klar_at is null and b.levererad_kravbindning is null
     and b.sammanfattning like '%lagd av migration 343%';
  if v_mingle is not null then
    alter table zeus_projektbyggen disable trigger zeus_projektbygge_guard;
    delete from zeus_projektbyggen where project_id = v_mingle;
    alter table zeus_projektbyggen enable trigger zeus_projektbygge_guard;
  end if;
end $rader343r$;

delete from zeus_installningar
 where nyckel in ('rokprov.pa', 'rokprov.tak_sek_per_natt', 'rokprov.mal_steg')
   and varde = standard;
