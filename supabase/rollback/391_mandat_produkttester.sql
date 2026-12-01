-- 391: återställ 132:s kända funktion och ta bort vakten för nya mandat.
do $kontroll391$
begin
  if (select prosrc from pg_proc where oid = 'public.zeus_ide_auto_rond(uuid)'::regprocedure)
     is distinct from $efter391$
declare
  t agent_tasks;
  i zeus_ideer;
  b zeus_ide_bedomningar;
  v_ide uuid;
  v_ronder int;
  v_max int := coalesce((zeus_installning('ide.max_ronder') #>> '{}')::int, 3);
  v_rad uuid;
  v_produktprov text[];
  v_tekniskt_omtag boolean;
  v_fraga text;
  v_arende uuid;
  v_signatur text;
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara workern startar en automatisk rond';
  end if;
  select * into t from agent_tasks where id = p_task;
  if not found or t.rad_roll is distinct from 'board' or t.status <> 'completed' then
    raise exception 'zeus_spärr: bara ett slutfört Board-uppdrag startar en automatisk rond';
  end if;
  select ide_id into v_ide from zeus_rad where id = t.rad_id;
  if v_ide is null then
    return jsonb_build_object('startad', false, 'orsak', 'inte en idé');
  end if;
  select * into i from zeus_ideer where id = v_ide for update;
  select * into b from zeus_ide_bedomningar where ide_id = v_ide order by version desc limit 1;
  if i.status <> 'vantar_godkannande' or b.board_task_id is distinct from p_task then
    return jsonb_build_object('ide_id', v_ide, 'startad', false, 'orsak', 'idén väntar inte på det här utlåtandet');
  end if;
  v_produktprov := public.zeus_ide_produkttester_391(b.utlatande);
  v_tekniskt_omtag := coalesce(b.utlatande_kod in ('KÖR', 'ÄNDRA'), false)
    and cardinality(v_produktprov) not between 3 and 5
    and i.kalla = 'tobias'
    and exists (select 1 from public.zeus_ide_underlag u
      where u.ide_id = i.id and u.task_id = i.bevakning_task_id);
  if b.utlatande_kod is distinct from 'ÄNDRA' and not v_tekniskt_omtag then
    return jsonb_build_object('ide_id', v_ide, 'startad', false, 'orsak', 'utlåtandet är ' || coalesce(b.utlatande_kod, 'okänt'));
  end if;
  select count(*) into v_ronder from zeus_rad where ide_id = v_ide;
  if v_ronder >= v_max then
    if v_tekniskt_omtag then
      v_signatur := i.id::text || ':' || b.sha;
      select h.id into v_arende from public.zeus_arende h
      where h.kalla = 'ide_produktprov' and h.signatur = v_signatur
      order by h.skapad_at desc limit 1;
      if v_arende is null then
        v_arende := public.zeus_arende_oppna(jsonb_build_object(
          'klass', 'arbete', 'ansvarig', 'codex', 'migration', '391',
          'kalla', 'ide_produktprov', 'signatur', v_signatur, 'task_id', p_task,
          'rubrik', 'Komplettera idéns verifierbara produktprov',
          'nasta_atgard', 'Ta fram de produktprov som saknas inom den föreslagna produktens omfattning.',
          'underlag', jsonb_build_object('ide_id', i.id, 'board_sha', b.sha, 'board_version', b.version,
            'board_task_id', p_task, 'produktprov_antal', cardinality(v_produktprov),
            'befintliga_produktprov', to_jsonb(v_produktprov), 'ronder', v_ronder)));
      end if;
      return jsonb_build_object('ide_id', v_ide, 'startad', false, 'orsak', 'produktprov saknas efter sista ronden',
        'ronder', v_ronder, 'arende_id', v_arende);
    end if;
    return jsonb_build_object('ide_id', v_ide, 'startad', false, 'orsak', 'taket för ronder är nått', 'ronder', v_ronder);
  end if;
  perform set_config('zeus.ide_fn', '1', true);
  update zeus_ideer set status = 'analys' where id = v_ide;
  perform set_config('zeus.ide_fn', '', true);
  if v_tekniskt_omtag then
    v_fraga := 'Komplettera styrelseunderlaget med 3–5 separata rader märkta Produktprov: för samma föreslagna produkt. '
      || 'Bevara de produkttester som redan finns: ' || coalesce(nullif(array_to_string(v_produktprov[1:3], ' | '), ''), 'inga')
      || '. Budget och stoppvillkor anges separat.';
    if b.utlatande_kod = 'ÄNDRA' then
      v_fraga := v_fraga || ' Styrelsens övriga underlag: ' || b.utlatande;
    end if;
  else
    v_fraga := 'Rond ' || (v_ronder + 1) || ' startades automatiskt efter The boards ÄNDRA. '
      || 'Åtgärda det The board efterfrågar: ' || b.utlatande;
  end if;
  v_rad := zeus_ide_rad_starta(v_ide, left(v_fraga, 1000));
  insert into agent_events (event_type, task_id, data)
  values ('ide_auto_rond', p_task, jsonb_build_object('ide_id', v_ide, 'rad_id', v_rad, 'rond', v_ronder + 1,
    'orsak', case when v_tekniskt_omtag then 'produkttester_saknas' else 'styrelsen_andra' end));
  return jsonb_build_object('ide_id', v_ide, 'startad', true, 'rad_id', v_rad, 'rond', v_ronder + 1);
end $efter391$ then
    raise exception '391 återställning: oväntad källa för zeus_ide_auto_rond';
  end if;
end $kontroll391$;

create or replace function public.zeus_ide_auto_rond(p_task uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  i zeus_ideer;
  b zeus_ide_bedomningar;
  v_ide uuid;
  v_ronder int;
  v_max int := coalesce((zeus_installning('ide.max_ronder') #>> '{}')::int, 3);
  v_rad uuid;
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara workern startar en automatisk rond';
  end if;
  select * into t from agent_tasks where id = p_task;
  if not found or t.rad_roll is distinct from 'board' or t.status <> 'completed' then
    raise exception 'zeus_spärr: bara ett slutfört Board-uppdrag startar en automatisk rond';
  end if;
  select ide_id into v_ide from zeus_rad where id = t.rad_id;
  if v_ide is null then
    return jsonb_build_object('startad', false, 'orsak', 'inte en idé');
  end if;
  select * into i from zeus_ideer where id = v_ide for update;
  select * into b from zeus_ide_bedomningar where ide_id = v_ide order by version desc limit 1;
  if i.status <> 'vantar_godkannande' or b.board_task_id is distinct from p_task then
    return jsonb_build_object('ide_id', v_ide, 'startad', false, 'orsak', 'idén väntar inte på det här utlåtandet');
  end if;
  if b.utlatande_kod is distinct from 'ÄNDRA' then
    return jsonb_build_object('ide_id', v_ide, 'startad', false, 'orsak', 'utlåtandet är ' || coalesce(b.utlatande_kod, 'okänt'));
  end if;
  select count(*) into v_ronder from zeus_rad where ide_id = v_ide;
  if v_ronder >= v_max then
    return jsonb_build_object('ide_id', v_ide, 'startad', false, 'orsak', 'taket för ronder är nått', 'ronder', v_ronder);
  end if;
  perform set_config('zeus.ide_fn', '1', true);
  update zeus_ideer set status = 'analys' where id = v_ide;
  perform set_config('zeus.ide_fn', '', true);
  v_rad := zeus_ide_rad_starta(v_ide, left('Rond ' || (v_ronder + 1) || ' startades automatiskt efter The boards ÄNDRA. '
                                          || 'Åtgärda det The board efterfrågar: ' || b.utlatande, 1000));
  insert into agent_events (event_type, task_id, data)
  values ('ide_auto_rond', p_task, jsonb_build_object('ide_id', v_ide, 'rad_id', v_rad, 'rond', v_ronder + 1));
  return jsonb_build_object('ide_id', v_ide, 'startad', true, 'rad_id', v_rad, 'rond', v_ronder + 1);
end $$;

drop function public.zeus_selftest_mandat_produkttester_391();
drop trigger zeus_ide_mandat_produkttester_391 on public.zeus_projektmandat;
drop function public.zeus_ide_mandat_produkttester_391();
drop function public.zeus_ide_mandat_sakkrav_391(jsonb,text);
drop function public.zeus_ide_produkttester_391(text);
drop function public.zeus_ide_maskinstopp_391(text);
drop function public.zeus_ide_standardkriterier_391();
drop function public.zeus_ide_kriterietext_391(text);
