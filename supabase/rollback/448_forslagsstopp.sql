-- 448. Återställ i en transaktion före eventuell återställning av 433. Befintliga ärenden och meddelanden står kvar.
-- Byt bara de granskade fragmenten. Kontrollera hela ursprungskällan per funktion.
do $patch$
declare
  f record;
  def text;
  rad int;
begin
  for f in select fn, hash, array_agg(a order by a) fore, array_agg(b order by a) efter
    from (values
      ('public.zeus_agarnotis_uppgift_klar_433(uuid,text,uuid)', '45f75eb83b24c7a9780659237fb9ca9c',
       $a$  v_id uuid;$a$,
       $b$  v_id uuid;
  v_fore text := current_setting('zeus.produktforslag_fn',true);$b$),
      ('public.zeus_agarnotis_uppgift_klar_433(uuid,text,uuid)', '45f75eb83b24c7a9780659237fb9ca9c',
       $a$  perform set_config('zeus.produktforslag_fn', '', true);$a$,
       $b$  perform set_config('zeus.produktforslag_fn', coalesce(v_fore,''), true);$b$),
      ('public.zeus_produktforslag_godkant_433()', '7b6a608d48a51868541b19dbc3733799',
       $a$    v_task := zeus_nasta_plan_lagg(new.project_id, 'produktforslag_433');$a$,
       $b$    -- Finns ingen plats tar ordinarie svep vid när en blir ledig.
    if zeus_fordelare_lediga_364() > 0 then
      v_task := zeus_nasta_plan_lagg(new.project_id, 'produktforslag_433');
    end if;$b$),
      ('public.zeus_produktforslag_bestall_433(uuid,text)', 'af2b09226d991958df5d018f3f709524',
       $a$  r := zeus_roll_vack_415(p_projekt, 'pm', 'skriva', null, zeus_produktforslag_underlag_433(p_projekt),$a$,
       $b$  begin
    r := zeus_roll_vack_415(p_projekt, 'pm', 'skriva', null, zeus_produktforslag_underlag_433(p_projekt),$b$),
      ('public.zeus_produktforslag_bestall_433(uuid,text)', 'af2b09226d991958df5d018f3f709524',
       $a$                          zeus_produktforslag_rollpaket_433());$a$,
       $b$                          zeus_produktforslag_rollpaket_433());
    if (r ->> 'lagt')::boolean is not true or r ->> 'task_id' is null then
      perform zeus_forslagsstopp_448(p_projekt,false);
      r := coalesce(r,'{}'::jsonb) || '{"lagt":false}'::jsonb;
    end if;
  exception when others then
    perform zeus_forslagsstopp_448(p_projekt,false);
    insert into agent_events(event_type,data) values ('produktforslag_fel_433',
      jsonb_build_object('project_id',p_projekt,'steg','bestall','sqlstate',sqlstate));
    return jsonb_build_object('lagt',false,'orsak','förslagsuppdraget kunde inte läggas');
  end;$b$),
      ('public.zeus_produktforslag_ur_uppdrag_433()', 'd8b0f5265ce3e2bd0ad664d7f8d620e1',
       $a$    values (new.id, 'produktforslag_fel_433', jsonb_build_object('project_id', v_pid, 'steg', 'svar', 'fel', left(sqlerrm, 300)));$a$,
       $b$    values (new.id, 'produktforslag_fel_433', jsonb_build_object('project_id', v_pid, 'steg', 'svar', 'fel', left(sqlerrm, 300)));
    -- Samma dygnsfönster som beställningen. Räkna unika uppdrag med fel,
    -- inte vanliga väntelägen eller upprepade händelser för ett enda uppdrag.
    if v_pid is not null and (select count(distinct u.task_id)
        from zeus_produktforslag_uppdrag_433(v_pid) u
        where u.created_at > now() - interval '24 hours'
          and exists (select 1 from agent_events e where e.task_id = u.task_id
                       and e.event_type = 'produktforslag_fel_433' and e.data ->> 'steg' = 'svar')) >= 3 then
      perform zeus_forslagsstopp_448(v_pid,true);
    end if;$b$),
      ('public.zeus_stopp_svar_339()', 'b0ca1b3b09e3776472056be0e0716f61',
       $a$      returning id into v_uppdrag;$a$,
       $b$      returning id into v_uppdrag;
      if v_uppdrag is null then
        -- Ingen exception här. Den skulle även ångra 433:s beställning.
        v_fel := 'Planeringsuppdraget lades inte. Kontrollera produktförslaget och projektets spärrar.';
        v_arende := zeus_stopp_arende_339(o.id, 'agarens_ja', v_fel);
        update zeus_agarbeslut set status = 'misslyckad', verkstalld_at = now(), resultat = v_fel where id = new.id;
        return null;
      end if;$b$),
      ('public.zeus_stoppvakt_svar()', '5e415dc684efcdd5d577dd301075cdbc',
       $a$          returning id into v_uppdrag;$a$,
       $b$          returning id into v_uppdrag;
          if v_uppdrag is null then
            update zeus_agarbeslut set status = 'misslyckad', verkstalld_at = now(),
              resultat = 'Planeringsuppdraget lades inte. Kontrollera produktförslaget och projektets spärrar.'
            where id = new.id;
            return null;
          end if;$b$),
      ('public.zeus_trad_skicka(uuid,text,text,uuid,uuid,uuid)', '6ab52df137b93719705552113d2757a4',
       $a$    insert into agent_events (task_id, event_type, data)
    values (v_task, 'byggplan_planering', jsonb_build_object('project_id', t.project_id, 'kalla', 'arbetsrum', 'trad_id', t.id));$a$,
       $b$    if v_task is not null then
      insert into agent_events (task_id, event_type, data)
      values (v_task, 'byggplan_planering', jsonb_build_object('project_id', t.project_id, 'kalla', 'arbetsrum', 'trad_id', t.id));
    end if;$b$),
      ('public.zeus_trad_skicka(uuid,text,text,uuid,uuid,uuid)', '6ab52df137b93719705552113d2757a4',
       $a$  returning id into v_id;$a$,
       $b$  returning id into v_id;
  if p_lage = 'planera' and v_task is null then
    insert into zeus_meddelanden(trad_id,project_id,roll,lage,text,svar_till)
    values(t.id,t.project_id,'zeus',p_lage,'Planeringsuppdraget lades inte. Kontrollera produktförslaget och projektets spärrar.',v_id);
  end if;$b$)
    ) as d(fn,hash,a,b) group by fn, hash order by fn
  loop
    def := pg_get_functiondef(f.fn::regprocedure);
    if md5(def) = f.hash then continue; end if;
    for rad in 1..cardinality(f.fore) loop
      def := replace(def, f.efter[rad], f.fore[rad]);
    end loop;
    if md5(def) <> f.hash then raise exception '448: kan inte återställa ändrad funktion %',f.fn; end if;
    execute def;
  end loop;
end $patch$;
drop function if exists public.zeus_selftest_forslagsstopp_448();
drop function if exists public.zeus_forslagsstopp_448(uuid,boolean);
