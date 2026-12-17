do $$
declare jobb text;
begin
  if to_regclass('cron.job') is not null then
    for jobb in select jobname from cron.job where jobname in ('zeus-vakt-476','zeus-morgon-476') loop
      perform cron.unschedule(jobb);
    end loop;
  end if;
end $$;
drop trigger if exists zz_register_476 on public.zeus_arende;
drop view if exists public.zeus_stopplista_476;
drop function if exists public.zeus_selftest_inget_fastnar_476();
drop function if exists public.zeus_morgonvakt_476();
drop function if exists public.zeus_action_puls_476();
drop function if exists public.zeus_morgonrapport_476();
drop function if exists public.zeus_vakt_476(uuid);
drop function if exists public.zeus_r6_476(public.zeus_arende,timestamptz,boolean);
drop function if exists public.zeus_om_kvitto_476(uuid,timestamptz);
drop function if exists public.zeus_om_puls_476(text,bigint);
drop function if exists public.zeus_avsluta_476(uuid,text);
drop function if exists public.zeus_overlamna_476(text,text,text,timestamptz,text,int,timestamptz,int);
drop function if exists public.zeus_beslut_476(uuid);
drop function if exists public.zeus_agarlarm_476(text,uuid);
drop function if exists public.zeus_akut_476(uuid,text);
drop function if exists public.zeus_notis_476(uuid,text,text);
drop function if exists public.zeus_ring_476();
drop function if exists public.zeus_arbetstid_476(timestamptz,timestamptz);
drop function if exists public.zeus_arbetsdag_476(date);
drop function if exists public.zeus_register_476();
drop function if exists public.zeus_reserv_476(text);
-- Behåll historiken. Återför specialroller till OM och notiser till 431:s frågor.
do $$
declare tidigare text:=current_setting('zeus.produktforslag_fn',true);
begin
  if exists(select from pg_attribute where attrelid='public.zeus_arende'::regclass and attname='frist_476') then
    update public.zeus_arende a set underlag=underlag||jsonb_build_object('historik_476',
      jsonb_build_object('roll',ansvarig,'gren',gren_476,'skrivare',skrivare_476,'frist',frist_476,
        'varv',varv_476,'steg',steg_476,'bevis',bevis_476,'om_sedan',om_sedan_476)),
      ansvarig=case when ansvarig like 'teammate:%' then 'om' else ansvarig end where kalla='overlamning';
    perform set_config('zeus.produktforslag_fn','1',true);
    update public.zeus_agarnotis set typ='fraga',text=left(typ||' '||text,300),
      larmdag_476=null,plats_476=null where typ in ('overlamning','om_vantar','om_svarar_inte','akut','vakt');
    perform set_config('zeus.produktforslag_fn',coalesce(tidigare,''),true);
  end if;
end $$;
drop index if exists public.zeus_kort_476;
alter table public.zeus_agarnotis drop constraint zeus_agarnotis_typ_check,
  add constraint zeus_agarnotis_typ_check check(typ in ('forslag_klart','fraga','uppgift_klar')),
  drop column if exists larmdag_476,drop column if exists plats_476,
  drop column if exists bunt_476,drop column if exists skickat_476;
alter table public.zeus_arende drop constraint zeus_arende_ansvarig_check,
  add constraint zeus_arende_ansvarig_check check(ansvarig ~ '^[a-z_-]{2,40}$'),
  drop column if exists frist_476,drop column if exists steg_476,drop column if exists varv_476,
  drop column if exists bevis_476,drop column if exists gren_476,drop column if exists skrivare_476,
  drop column if exists om_sedan_476;
delete from public.zeus_agarko_klass where bunt_prefix='overlamning476';
