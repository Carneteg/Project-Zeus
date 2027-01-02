-- 540: tillbaka till 431:s notis, 499:s beslutskö och panelen i skuggläge. Kör i en transaktion. Stoppar om en senare migration
-- har ändrat någon av källorna. Förslag som väntar på panelen eller projektledaren släpps först till ägaren.
-- Data: projektledarens svar per fynd och tabellen zeus_forslagspanel_vantan_540 tas bort. Nya förslagsversioner, frågor, notiser,
-- uppdrag och händelser står kvar som historik. Kan köras igen (gör då ingenting).
do $ater540$
declare
  d text;
  v_id uuid;
begin
  if to_regclass('public.zeus_forslagspanel_vantan_540') is null then
    raise notice '540: inte installerad; ingenting ändrat.';
    return;
  end if;
  if md5(pg_get_functiondef('public.zeus_produktforslag_skapa_431(uuid,jsonb)'::regprocedure)) <> 'f04f9936c3f1c6f84f9121f7d38293b7'
     or md5(pg_get_viewdef('public.zeus_beslutsko'::regclass)) <> 'f6f733dd02d52bc89f7ec557d5d5df23'
     or md5(pg_get_functiondef('public.zeus_selftest_beslutsko_forslag_499()'::regprocedure)) <> 'c3af997fc28f8b248bd11cace8f483cc' then
    raise exception '540: en senare ändring i skapa_431, zeus_beslutsko eller 499:s självtest; ingenting ändrat.';
  end if;
  if to_regclass('cron.job') is not null then
    if exists (select 1 from cron.job where jobname = 'zeus-forslagspanel-540') then
      perform cron.unschedule('zeus-forslagspanel-540');
    end if;
  end if;
  for v_id in select forslag_id from public.zeus_forslagspanel_vantan_540 where lage <> 'klar' order by startad_at loop
    perform public.zeus_forslagspanel_slapp_540(v_id, 'avstangd', '540 togs bort');
  end loop;

  d := pg_get_functiondef('public.zeus_produktforslag_skapa_431(uuid,jsonb)'::regprocedure);
  execute replace(d, $t$  -- 540: läser panelen förslaget först kommer notisen när väntan är slut.
  if not zeus_forslagspanel_borja_540(ny.id) then
  insert into zeus_agarnotis (project_id, typ, text, ref_id)
  values (p_projekt, 'forslag_klart',
          'Produktförslag version ' || ny.version || ' väntar på ditt svar: ' || left(ny.vad, 200), ny.id);
  end if;
$t$, $t$  insert into zeus_agarnotis (project_id, typ, text, ref_id)
  values (p_projekt, 'forslag_klart',
          'Produktförslag version ' || ny.version || ' väntar på ditt svar: ' || left(ny.vad, 200), ny.id);
$t$);
  d := rtrim(pg_get_viewdef('public.zeus_beslutsko'::regclass), '; ' || chr(10));
  execute 'create or replace view public.zeus_beslutsko with (security_invoker = true) as ' || replace(d, $t$ AND (NOT (EXISTS ( SELECT 1
           FROM zeus_forslagspanel_vantan_540 v
          WHERE ((v.forslag_id = f.id) AND (v.lage <> 'klar'::text) AND (now() < (v.senast_at + '00:15:00'::interval))))))$t$, '');
  d := pg_get_functiondef('public.zeus_selftest_beslutsko_forslag_499()'::regprocedure);
  execute replace(d, $t$     and not exists (select 1 from zeus_forslagspanel_vantan_540 v where v.forslag_id = f.id and v.lage <> 'klar'
                        and now() < v.senast_at + interval '15 minutes')  -- 540
     and (select count(*) from zeus_beslutsko k where$t$, $t$     and (select count(*) from zeus_beslutsko k where$t$);
  if md5(pg_get_functiondef('public.zeus_produktforslag_skapa_431(uuid,jsonb)'::regprocedure)) <> 'f64a1f00d20af1a84b980df873663162'
     or md5(pg_get_viewdef('public.zeus_beslutsko'::regclass)) <> 'c88b8ad5f460e499462a5c41882094d6'
     or md5(pg_get_functiondef('public.zeus_selftest_beslutsko_forslag_499()'::regprocedure)) <> '09f13e297dab208fa288b34706c9ff6f' then
    raise exception '540: fel slutkälla vid återställningen; ingenting ändrat.';
  end if;
end $ater540$;

drop function if exists public.zeus_selftest_forslagspanel_540();
drop function if exists public.zeus_forslagspanel_svep_540();
drop function if exists public.zeus_forslagspanel_steg_540(uuid);
drop function if exists public.zeus_forslagspanel_ta_emot_540(uuid);
drop function if exists public.zeus_forslagspanel_pm_text_540(uuid, uuid[]);
drop function if exists public.zeus_forslagspanel_falt_540(uuid);
drop function if exists public.zeus_forslagspanel_rollpaket_540();
drop function if exists public.zeus_forslagspanel_slapp_540(uuid, text, text, uuid);
drop function if exists public.zeus_forslagspanel_borja_540(uuid);
drop table if exists public.zeus_forslagspanel_vantan_540;
alter table public.zeus_forslagspanel_fynd_450
  drop constraint if exists zeus_forslagspanel_fynd_450_pm_540,
  drop column if exists pm_utfall,
  drop column if exists pm_skal,
  drop column if exists pm_at;
delete from public.zeus_installningar where nyckel in ('forslagspanel.aktiv', 'forslagspanel.max_minuter');
