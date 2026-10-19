-- 087: Ett test som bygget satt att hoppas över är aldrig grönt (ADR-002,
-- andra omgången). Uppföljning av 085, som kördes i drift 2026-10-17 utan
-- den här kontrollen.
--
-- Workern (leverans.Leverans.nya_hoppningar) lägger raderna som bygget har
-- lagt till och som hoppar över ett test eller väntar sig fel i
-- p_tester.nya_hoppningar. Kvittot räknar då testerna som röda: en rättning
-- med raderna som fynd, eller en eskalering när rättningarna är slut.
-- Hoppningar som sviten redan hade (ett verktyg som saknas på datorn) är
-- tillåtna; workern kräver att minst ett test faktiskt kördes.
--
-- Bara en ny version av zeus_leverans_kvittera; inga data ändras.
-- Självtestet zeus_selftest_hoppningar ligger i 088.

-- Levererad kräver gröna tester och, med granskning.bygge på, en godkänd
-- granskning av samma uppdrag. Annars en rättning eller en eskalering.
create or replace function zeus_leverans_kvittera(p_task_id uuid, p_branch text, p_commit_sha text,
                                                  p_filer text[], p_tester jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  v_b uuid;
  v_id uuid;
  v_esk uuid;
  v_ratt uuid;
  v_gr zeus_granskningar;
  v_krav boolean := coalesce((zeus_installning('granskning.bygge') #>> '{}')::boolean, true);
  -- Ett test som bygget satt att hoppas över är aldrig grönt (ADR-002).
  v_gron boolean := coalesce((p_tester ->> 'ok')::boolean, false)
                    and coalesce(jsonb_array_length(case when jsonb_typeof(p_tester -> 'nya_hoppningar') = 'array'
                                                         then p_tester -> 'nya_hoppningar' end), 0) = 0;
  v_lev boolean;
  v_vad text;
  v_kod text;
  v_fraga text;
  f text;
begin
  select * into t from agent_tasks where id = p_task_id;
  if not found or t.bygg_godkannande_id is null or t.source is distinct from 'bygge' then
    raise exception 'zeus_spärr: kvitto ges bara för ett godkänt bygge';
  end if;
  if not exists (select 1 from zeus_bygggodkannanden where id = t.bygg_godkannande_id and status = 'giltig') then
    raise exception 'zeus_spärr: byggets godkännande är inte giltigt';
  end if;
  if t.status not in ('claimed', 'running') then
    raise exception 'zeus_spärr: kvittot skrivs medan bygget körs';
  end if;
  if p_branch is distinct from 'zeus/b-' || left(t.id::text, 8) then
    raise exception 'zeus_spärr: grenen ska vara zeus/b-%', left(t.id::text, 8);
  end if;
  foreach f in array coalesce(p_filer, '{}') loop
    if f is null or f = '' or f ~ '(^/|^[A-Za-z]:|\.\.|\\)' or length(f) > 300 then
      raise exception 'zeus_spärr: filerna ska vara sökvägar i repot';
    end if;
  end loop;
  select * into v_gr from zeus_granskningar where task_id = p_task_id;
  if found and v_gr.commit_sha <> left(p_commit_sha, length(v_gr.commit_sha)) then
    raise exception 'zeus_spärr: granskningen gäller en annan commit';
  end if;
  v_b := zeus_uppdrag_bestallning(p_task_id);
  perform set_config('zeus.bestallning_fn', '1', true);
  insert into zeus_leveranskvitton (task_id, bestallning_id, branch, commit_sha, filer, tester)
  values (p_task_id, v_b, p_branch, p_commit_sha, coalesce(p_filer, '{}'), p_tester)
  returning id into v_id;
  perform set_config('zeus.bestallning_fn', '', true);

  v_lev := v_gron and (not v_krav or coalesce(v_gr.godkand, false));
  if v_lev then
    if v_b is not null then
      perform zeus_bestallning_overga(v_b, 'levererad', 'kvitto: ' || left(p_commit_sha, 12) || ', tester gröna'
              || case when v_gr.id is not null then ', granskning godkänd' else '' end, false);
    end if;
  else
    if not v_gron then
      v_kod := 'tester_roda';
      v_vad := case when jsonb_typeof(p_tester -> 'nya_hoppningar') = 'array' and jsonb_array_length(p_tester -> 'nya_hoppningar') > 0
                    then E'Bygget lade till rader som hoppar över tester eller väntar sig fel. Ta bort dem och rätta felet i stället:\n'
                         || (select string_agg('- ' || x, E'\n') from jsonb_array_elements_text(p_tester -> 'nya_hoppningar') x) || E'\n'
                    else '' end
               || 'Testerna är röda (' || coalesce(p_tester ->> 'misslyckade', '?') || ' fel). Felande tester: '
               || coalesce((select string_agg(x, ', ') from jsonb_array_elements_text(coalesce(p_tester -> 'fel_tester', '[]')) x), 'namn saknas')
               || E'\nUtdrag:\n' || coalesce((select string_agg(x, E'\n') from jsonb_array_elements_text(coalesce(p_tester -> 'utdrag', '[]')) x), '');
      v_fraga := 'Testerna är röda på ' || p_branch || ' (' || left(p_commit_sha, 12) || ') och rättningarna är slut. Fortsätt med ett nytt bygge, eller stoppa?';
    elsif v_gr.id is null then
      v_kod := 'granskning_underkand';
      v_fraga := 'Bygget på ' || p_branch || ' (' || left(p_commit_sha, 12) || ') kunde inte granskas. Fortsätt med ett nytt bygge, eller stoppa?';
    else
      v_kod := 'granskning_underkand';
      v_vad := 'Granskaren (' || v_gr.granskare_leverantor || ') svarade ' || v_gr.utlatande
               || case when not v_gr.oberoende then ', men var samma leverantör som byggaren' else '' end || E'.\n'
               || coalesce((select string_agg('- ' || x, E'\n') from jsonb_array_elements_text(v_gr.blockerande) x), '');
      v_fraga := left('Granskningen godkände inte ' || p_branch || ' (' || v_gr.utlatande
               || case when not v_gr.oberoende then ', samma leverantör som byggaren' else '' end
               || '): ' || coalesce(v_gr.blockerande ->> 0, v_gr.sammanfattning), 440) || ' Fortsätt eller stoppa?';
    end if;
    -- Granskaren avslår (fel angreppssätt) eller ingen granskning: ingen automatisk rättning.
    if v_vad is not null and coalesce(v_gr.utlatande, '') <> 'avsla' and (v_gron is false or v_gr.oberoende or not
         coalesce((zeus_installning('granskning.annan_leverantor') #>> '{}')::boolean, true)) then
      v_ratt := zeus_bygg_rattning(p_task_id, v_vad);
    end if;
    if v_ratt is null and v_b is not null then
      v_esk := zeus_bestallning_eskalera(v_b, p_task_id, v_kod, v_fraga);
    end if;
  end if;
  return jsonb_build_object('kvitto_id', v_id, 'bestallning_id', v_b, 'levererad', v_lev,
                            'eskalering_id', v_esk, 'rattning_task_id', v_ratt,
                            'granskning', case when v_gr.id is null then null
                                               else jsonb_build_object('utlatande', v_gr.utlatande, 'godkand', v_gr.godkand,
                                                                       'oberoende', v_gr.oberoende) end);
end $$;

revoke execute on function zeus_leverans_kvittera(uuid, text, text, text[], jsonb) from public, anon, authenticated;
grant execute on function zeus_leverans_kvittera(uuid, text, text, text[], jsonb) to service_role;
