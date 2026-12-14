-- Kör på PG16 efter 427 och 447 i en isolerad testdatabas. En subtransaktion
-- per provomgång. Inga uppdrag, ärenden eller inställningar lämnas kvar.
do $prov447$
declare
  p uuid;
  t uuid;
  s uuid;
  ide uuid;
  aldre_kort uuid;
  i int;
  gammal boolean;
  orsak text;
  grans timestamptz := zeus_baslinje_omforsok_fran_386();
begin
  foreach gammal in array array[true,false] loop
    begin
      perform set_config('request.jwt.claims','',true);
      perform set_config('zeus.moln_dispatch_av','1',true);
      update zeus_installningar set varde='false' where nyckel in ('nodstopp','exekverare.molnet');
      update zeus_installningar set varde='true' where nyckel='bygge.planera_auto';
      insert into board_projects (name,thesis,status) values
        ('BugHunter prov 447','Tre avslag på citatkontroll.','aktiv') returning id into p;
      perform set_config('zeus.forstaelse_fn','1',true);
      perform set_config('zeus.ide_fn','1',true);
      insert into zeus_ideer(workspace_id,titel,kort,kalla,status,project_id)
        values((select id from zeus_workspaces where slug='zeus'),'BugHunter prov 447',
            '{"problem":"Tre nekade analyser."}','tobias','godkand',p) returning id into ide;
      insert into zeus_projektmandat(project_id,ide_id,budget_bygge_sek,budget_verktyg_sek,budget_annonser_sek,mandat,kommentar,kalla)
        values(p,ide,600,0,0,'{}','Fixtur för 447.','import');
      perform set_config('zeus.ide_fn','',true);
      insert into zeus_projekt_forstaelse(project_id,kalla) values(p,'svep') on conflict do nothing;
      insert into zeus_projekt_underlag_ko(project_id,behovs,omgang,retry_at) values(p,false,1,now()+interval '1 day')
        on conflict(project_id) do update set behovs=false,omgang=1;
      insert into zeus_projekt_utdrag(project_id,omgang,kalla,sokvag,sha,text,last)
        values(p,1,'ide','ide/kort',repeat('a',64),'Godkänd idé med underlag.',true);
      for i in 1..3 loop
        insert into agent_tasks(goal,workspace_id,status,created_at,completed_at)
          values('[TEXTLÄGE] [PROJEKTANALYS '||p||'] omgång 1 försök '||i,
            (select id from zeus_workspaces where slug='zeus'),'completed',
            case when gammal then grans - (4-i)*interval '1 day' else clock_timestamp() end,
            clock_timestamp()) returning id into t;
        if gammal and i=1 then
          -- Den första körningen står först utan rapport och utan diagnos.
          -- 270:s äldre fråga för samma begäran är redan i beslutskön.
          aldre_kort := zeus_baslinjehinder_fraga_270(p);
          if not exists(select from zeus_agarbeslut where id=aldre_kort and status='vantar'
                        and bunt like 'baslinjehinder270:%') then
            raise exception '447: fixturen saknar den äldre frågan';
          end if;
        end if;
        insert into agent_events(task_id,event_type,data)
          values(t,'projektanalys_nekad','{"kod":"P0001","orsak":"citatet PRIVAT står inte i ide/efterfragan"}');
      end loop;
      perform set_config('zeus.forstaelse_fn','',true);
      orsak := zeus_nasta_plan_hinder(p);
      if orsak is distinct from 'vantar: projektets baslinjeanalys nekades utan sparad rapport (447)' then
        raise exception '447: fel spärrtext %',orsak;
      end if;
      update zeus_installningar set varde='true' where nyckel='nodstopp';
      perform zeus_baslinjehinder_fraga_270(p);
      if exists(select from zeus_arende where project_id=p) then raise exception '447: bröt nödstopp'; end if;
      update zeus_installningar set varde='false' where nyckel='nodstopp';
      perform zeus_baslinjehinder_fraga_270(p);
      perform zeus_baslinje_omforsok_hantera_386(t);
      perform zeus_baslinjehinder_fraga_270(p);
      if (select count(*) from zeus_arende where project_id=p) <> 1
        or not exists(select from zeus_arende where project_id=p and task_id=t and ansvarig='claude'
            and migration=case when gammal then '447' else '386' end and antal=1 and beskrivning not like '%PRIVAT%')
        or exists(select from zeus_agarbeslut where project_id=p and status='vantar')
        or (gammal and not exists(select from zeus_agarbeslut where id=aldre_kort and status='inaktuell'))
        or (select count(*) from agent_tasks where goal like '[TEXTLÄGE] [PROJEKTANALYS '||p||']%') <> 3 then
        raise exception '447: fel ärende, ägarkort eller extra försök (äldre %)',gammal;
      end if;
      perform set_config('zeus.forstaelse_fn','1',true);
      insert into agent_tasks(goal,workspace_id,created_at)
        values('[TEXTLÄGE] [PROJEKTANALYS '||p||'] omgång 1 ny analys',
          (select id from zeus_workspaces where slug='zeus'),clock_timestamp()) returning id into s;
      if zeus_baslinje_nekad_447(p) is not null then raise exception '447: gammalt avslag lever kvar'; end if;
      insert into zeus_projektanalys(project_id,version,omgang,mall_version,status,rapport,framtid,gap,intakt_db,citat,skapad_at)
        values(p,1,1,1,'vantar_svar','{}','{}','[]','{}',1,clock_timestamp());
      perform set_config('zeus.forstaelse_fn','',true);
      s := zeus_baslinjehinder_fraga_270(p);
      if s is null or not exists(select from zeus_agarbeslut where id=s and status='vantar' and bunt='baslinje')
         or zeus_nasta_plan_hinder(p) is distinct from 'vantar: projektets baslinje väntar på ägarens Proceed eller Adjust (237)'
         or exists(select from zeus_arende where project_id=p and migration='447' and status <> 'lost') then
        raise exception '447: en sparad rapport ska ge ägaren en fråga och lösa det äldre ärendet';
      end if;
      raise exception using errcode='ZX447',message='rulla tillbaka';
    exception when sqlstate 'ZX447' then
      raise notice '447 OK, äldre avslag %',gammal;
    end;
  end loop;
end $prov447$;
