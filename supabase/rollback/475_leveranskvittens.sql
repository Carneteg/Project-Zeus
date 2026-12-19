do $$
declare r record; src text;
begin
  for r in select * from (values
    -- 335 och 426 låser källan för 269 och för 335:s egen kontroll.
    ('public.zeus_selftest_kontrollprov_335()','','9e1e13995b29795413b6c591d1e625f1','eb87e62fb72de477895b4d920800aa21'),
    ('public.zeus_selftest_teknisk_plan_426()','','fd6781169d2a6853786477e41a4d3737','15d1a358e62a9de8c1912ad8948185ab'),
    ('public.zeus_selftest_teknisk_plan_426()','','6b92c31145a7754e4b6c25faa4c9493a','f5d8f587315c0935eaf0490ab53adf38'),
    ('public.zeus_utredning_svep()','',$a$perform zeus_leveranssvep_475();
  perform zeus_utredning_agarfraga_svep_269();$a$,$b$perform zeus_utredning_agarfraga_svep_269();$b$),
    ('public.zeus_utredning_svep()','',$a$where a.klass in ('incident', 'arbete') and ((a.status='oppen' and a.ansvarig='zeus')
       or zeus_leveranssteg_475(a)='utred')$a$,$b$where a.status = 'oppen' and a.klass in ('incident', 'arbete') and a.ansvarig <> 'agaren'
       and (a.klass = 'incident' or a.ansvarig = 'zeus')$b$),
    ('public.zeus_utredning_starta(uuid,text)','',$a$a.klass = 'info' or a.ansvarig = 'agaren'
     or ((a.status <> 'oppen' or (a.klass = 'arbete' and a.ansvarig <> 'zeus'))
         and not coalesce(p_via='svep' and zeus_leveranssteg_475(a)='utred',false))$a$,$b$a.status <> 'oppen' or a.klass = 'info' or a.ansvarig = 'agaren'
     or (a.klass = 'arbete' and a.ansvarig <> 'zeus')$b$),
    ('public.zeus_utredning_starta(uuid,text)','',$a$v_val := zeus_utredning_valj_modell(v_inbl);
  -- Ingen tidigare ägarfråga från 335 för olevererade ärenden.
  if v_val is null and zeus_leveranssteg_475(a)='utred' then return null; end if;$a$,$b$v_val := zeus_utredning_valj_modell(v_inbl);$b$),
    ('public.zeus_utredning_agarfraga_269(uuid)','',$a$if a.eskalerad_at_475 is not null then
    perform pg_advisory_xact_lock(hashtextextended(a.signatur,475));
    select b.id into v_id from zeus_arende x join zeus_agarbeslut b on b.bunt='utredning269:'||x.id
      where x.signatur=a.signatur and (x.status in ('oppen','pagar') or b.status='vantar')
      order by b.skapad_at limit 1;
    if found then
      if not exists(select from zeus_agarbeslut where id=v_id and bunt='utredning269:'||a.id)
        and not exists(select from zeus_sjalvandring where vad='utredning' and nyckel='riktning:'||a.id) then
        perform zeus_utredning_logga('utredning',a.project_id,'riktning:'||a.id,'oppen','beslut',
          'Befintligt ägarkort för samma signatur (475).',jsonb_build_object('arende',a.id,'fraga',v_id));
      end if;
      return v_id;
    end if;
  elsif exists (select 1 from zeus_utredning where arende_id = a.id and status = 'pagar') then return null;
  end if;$a$,$b$if exists (select 1 from zeus_utredning where arende_id = a.id and status = 'pagar') then return null; end if;$b$)
  ) v(fn,hash,fore,efter) loop
    src:=pg_get_functiondef(r.fn::regprocedure);
    if (r.hash<>'' and md5(src)<>r.hash) or strpos(src,r.fore)=0 then raise exception '475 okänd källa %',r.fn; end if;
    execute replace(src,r.fore,r.efter);
  end loop;
end $$;
drop function public.zeus_selftest_leveranskvittens_475();
drop function public.zeus_leveranssvep_475(uuid);
drop function public.zeus_leveranssteg_475(public.zeus_arende);
drop function public.zeus_leveranskvittens_475(uuid,text,timestamptz);
drop trigger zeus_leveransvakt_475 on public.zeus_arende;
drop function public.zeus_leveransvakt_475();
-- Behåll kvittenshändelser, utredningar, tilldelningar och beslut.
alter table public.zeus_arende drop column leverans_sedan_475,drop column kvittens_av_475,
  drop column kvitterad_at_475,drop column eskalerad_at_475;
