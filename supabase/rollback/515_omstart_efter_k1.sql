-- 515: 508 och 513 gäller åter bara granskarens sakfel, ordagrant som före 515. Ett väntande kort om ett K1-stopp får tillbaka
-- 339:s fråga om en ny plan (texten som 513 sparade), och ett väntande kort i 513:s egen serie avslutas. Order som redan har
-- startats om och loggen står kvar. Stoppar om en senare migration har ändrat funktionerna. Kör före en eventuell
-- återställning av 513, i en transaktion. En andra körning ändrar ingenting.
do $ater515$
declare
  r record;
begin
  if to_regprocedure('public.zeus_stoppfel_515(text)') is null then
    return;
  end if;
  for r in select * from (values
    ('public.zeus_sakfel_kvar_508(uuid)', '61ea95cd986ebe4530dca7860de4b62c'),
    ('public.zeus_sakfel_till_agaren_508()', '3f8ecf23fbfaf8f1b40c6112d0773b58'),
    ('public.zeus_omstart_hinder_513(uuid)', '4c3cad21a9a023a98b466701b37940d3'),
    ('public.zeus_omstart_mal_513(text,text,text,text)', 'a12f28a0d843ee79d9fbf606f758cfdf'),
    ('public.zeus_omstart_senast_513(text)', '11bb55d0344a236c78be069883a3ead5'),
    ('public.zeus_omstart_text_513(uuid)', 'c6770458e0c358d9bf28db8b8ff7a312')) v(fn, summa) loop
    if to_regprocedure(r.fn) is null or md5(pg_get_functiondef(to_regprocedure(r.fn))) <> r.summa then
      raise exception '515: oväntad version av %', r.fn;
    end if;
  end loop;
  update zeus_agarbeslut b
     set rubrik = e.data #>> '{fore,rubrik}', forklaring = e.data #>> '{fore,forklaring}',
         rekommendation = e.data #>> '{fore,rekommendation}', risk = e.data #>> '{fore,risk}',
         alternativ = e.data #> '{fore,alternativ}', vid_ja = e.data #>> '{fore,vid_ja}',
         vid_nej = e.data #>> '{fore,vid_nej}'
    from agent_events e
   where e.event_type = 'omstart_erbjuden_513' and e.data ->> 'fraga' = b.id::text and b.status = 'vantar'
     and zeus_sakfel_kvar_508((e.data ->> 'order')::uuid) like 'K1 %';
  update zeus_agarbeslut b set status = 'inaktuell', verkstalld_at = now(), resultat = 'Funktionen för nya försök efter publiceringskontrollen är borttagen; frågan gäller inte.'
   where b.bunt like 'omstart513:%' and b.status = 'vantar'
     and exists (select 1 from zeus_byggorder o where o.plan_id::text = split_part(b.bunt, ':', 2) and o.del_nr::text = split_part(b.bunt, ':', 3)
                   and o.status = 'stoppad' and zeus_sakfel_kvar_508(o.id) like 'K1 %');
  execute $e1$create or replace function public.zeus_sakfel_kvar_508(p_order uuid) returns text
language sql stable security definer set search_path = public, pg_temp as $fn$
  select case when x.utfall like 'Granskaren: Sakfel: %' then x.utfall end
    from zeus_byggorder o join zeus_byggorder x on x.plan_id = o.plan_id and x.del_nr = o.del_nr and x.forsok <= o.forsok
   where o.id = p_order
     and (x.utfall like 'Granskaren: Sakfel: %' or x.utfall like 'K1 %' or x.utfall like 'Godkänd men %')
   order by x.forsok desc limit 1
$fn$$e1$;
  execute $e2$create or replace function public.zeus_sakfel_till_agaren_508() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  o zeus_byggorder;
  v_sakfel text;
  v_fraga uuid;
  v_arende uuid;
  v_hinder text;
begin
  select * into o from zeus_byggorder x where x.id::text = new.data ->> 'order' and x.status = 'stoppad';
  v_sakfel := zeus_sakfel_kvar_508(o.id);
  -- Hämtas ordern igen drar 339 tillbaka frågan (inaktuell); stoppas den sedan på nytt ska ägaren få den igen.
  if v_sakfel is null or exists (
       select 1 from agent_events e
        where e.event_type = 'sakfel_till_agaren_508' and e.data ->> 'order' = o.id::text
          and (exists (select 1 from zeus_agarbeslut b where b.id::text = e.data ->> 'fraga' and b.status <> 'inaktuell')
               or exists (select 1 from zeus_arende a where a.id::text = e.data ->> 'arende' and a.status in ('oppen', 'pagar')))) then
    return null;
  end if;
  -- Utan 424:s händelse skulle 339 dra tillbaka frågan och bygga om delen med en annan modellfamilj. Den här triggern
  -- ställer frågan när händelsen loggas.
  if new.event_type <> 'byggorder_tekniskt_stopp_424' then
    insert into agent_events (task_id, event_type, data)
    values (o.task_id, 'byggorder_tekniskt_stopp_424', jsonb_build_object('order', o.id, 'project_id', o.project_id,
            'plan_id', o.plan_id, 'del_nr', o.del_nr, 'forsok', o.forsok, 'via', 'sakfel508', 'skal', left(v_sakfel, 1000)));
    return null;
  end if;
  begin
    v_fraga := zeus_stopp_fraga_339(o.id, 'Granskaren fann ett sakfel som inte är rättat, och Zeus kan inte rätta det själv. '
      || 'Inget är mergat; du avgör hur delen går vidare.'
      || case when o.utfall is distinct from v_sakfel then ' Sakfelet: ' || substr(v_sakfel, 21) else '' end);
    if v_fraga is not null and not exists (select 1 from zeus_agarbeslut b where b.id = v_fraga and b.status = 'vantar') then
      v_hinder := 'ägaren har redan svarat på en tidigare fråga om delen (' || v_fraga || ').';
      v_fraga := null;
    end if;
  exception when others then
    v_hinder := left(sqlerrm, 500);
  end;
  if v_fraga is null then
    v_arende := zeus_arende_oppna(jsonb_build_object(
      'klass', 'arbete', 'kalla', 'stoppad_del', 'ansvarig', 'claude', 'project_id', o.project_id, 'order_id', o.id,
      'signatur', zeus_stopp_bunt_339(o.plan_id, o.del_nr) || ':' || o.id::text,
      'rubrik', left('Sakfel stoppar del ' || o.del_nr || ' ' || o.titel, 200),
      'beskrivning', left('Granskaren fann ett sakfel som inte är rättat, och Zeus kan inte rätta det själv. ' || v_sakfel
                          || E'\n' || 'Ägaren har inte fått frågan: ' || coalesce(v_hinder, 'den blev ett ärende i stället för ett kort.'), 4000),
      'nasta_atgard', 'Claude: häv hindret och låt ägaren avgöra hur delen går vidare. Zeus gör inget eget försök och planerar inte om delen (508).',
      'underlag', jsonb_build_object('migration', '508', 'typ', 'sakfel', 'plan', o.plan_id, 'del_nr', o.del_nr, 'order', o.id,
                                     'hinder', v_hinder)));
  end if;
  insert into agent_events (task_id, event_type, data)
  values (o.task_id, 'sakfel_till_agaren_508', jsonb_build_object('order', o.id, 'project_id', o.project_id,
          'fraga', v_fraga, 'arende', v_arende, 'hinder', v_hinder));
  return null;
exception when others then
  insert into agent_events (event_type, data)
  values ('sakfel508_fel', jsonb_build_object('order', new.data ->> 'order', 'kod', sqlstate, 'fel', left(sqlerrm, 300)));
  return null;
end $fn$$e2$;
  execute $e3$create or replace function public.zeus_omstart_hinder_513(p_order uuid) returns text
language plpgsql stable security definer set search_path = public, pg_temp as $fn$
declare
  o zeus_byggorder;
begin
  select * into o from zeus_byggorder where id = p_order;
  if o.id is null or o.status <> 'stoppad'
     or exists (select 1 from zeus_byggorder x where x.plan_id = o.plan_id and x.del_nr = o.del_nr and x.forsok > o.forsok) then
    return 'Delen är inte stoppad.';
  end if;
  if not exists (select 1 from zeus_byggplaner pl where pl.id = o.plan_id and pl.status = 'godkand') then
    return 'Planen gäller inte längre.';
  end if;
  if not exists (select 1 from board_projects bp where bp.id = o.project_id and bp.status = 'aktiv'
                   and bp.phase not in ('Pausat', 'Avvecklat') and not zeus_projekt_pausar(bp.id)) then
    return 'Projektet är inte aktivt.';
  end if;
  if zeus_sakfel_kvar_508(o.id) is null then
    return 'Delen stoppades inte av ett sakfel från granskaren.';
  end if;
  if (select count(*) from agent_events e where e.event_type = 'omstart_513'
        and e.data ->> 'plan' = o.plan_id::text and e.data ->> 'del_nr' = o.del_nr::text) >= 2 then
    return 'Delen har redan fått två nya försök.';
  end if;
  if o.budget_sek > zeus_byggplan_kvar(o.project_id) then
    return 'Byggbudgeten räcker inte till ett nytt försök.';
  end if;
  return null;
end $fn$$e3$;
  execute $e4$create or replace function public.zeus_omstart_mal_513(p_mal text, p_sakfel text, p_senast text, p_kommentar text) returns text
language sql immutable set search_path = public, pg_temp as $fn$
  select left(case when length(p_mal) + length(t.x) > 4000 then split_part(p_mal, E'\n\nNytt försök efter ägarens ja.', 1) else p_mal end,
              4000 - length(t.x)) || t.x
    from (select E'\n\nNytt försök efter ägarens ja. Granskarens fel i koden: '
                 || left(regexp_replace(p_sakfel, '^Granskaren: Sakfel: ', ''), 1500)
                 || coalesce(E'\nDet senaste försöket stoppades av: ' || left(p_senast, 400), '')
                 || E'\nRätta det och lägg till prov som visar att felet är borta. Allt annat i delen gäller som förut.'
                 || coalesce(E'\nÄgarens kommentar: ' || left(nullif(btrim(p_kommentar), ''), 1000), '') as x) t
$fn$$e4$;
  execute $e5$create or replace function public.zeus_omstart_senast_513(p_utfall text) returns text
language sql immutable set search_path = public, pg_temp as $fn$
  select case when p_utfall !~ '^Granskaren: Sakfel: ' then nullif(btrim(regexp_replace(p_utfall, '\s+', ' ', 'g')), '') end
$fn$$e5$;
  execute $e6$create or replace function public.zeus_omstart_text_513(p_order uuid) returns jsonb
language sql stable security definer set search_path = public, pg_temp as $fn$
  select jsonb_build_object(
           'rubrik', left('Ska Zeus försöka igen med del ' || o.del_nr || ' i ' || split_part(bp.name, ':', 1) || ': ' || o.titel, 200),
           'forklaring', 'Granskaren hittade ett fel i koden, och Zeus egna försök är slut. Inget av koden är inlagt.' || E'\n'
             || 'Felet: ' || left(regexp_replace(substr(zeus_sakfel_kvar_508(o.id), 21), '\s+', ' ', 'g'), 700)
             || coalesce(E'\nDet senaste försöket stoppades av något annat: ' || left(zeus_omstart_senast_513(o.utfall), 300), ''),
           'rekommendation', 'Ja – ett nytt försök med samma del. Byggaren får granskarens fel.',
           'risk', 'Granskaren kan hitta ett nytt fel. Då står delen still igen och du får en ny fråga.'
             || coalesce(' Förra försöket kostade ' || replace(round(o.kostnad_sek, 2)::text, '.', ',') || ' kr.', ''),
           'alternativ', jsonb_build_array('Ja: försök igen med samma del', 'Nej: delen står kvar stoppad'),
           'vid_ja', 'Zeus bygger delen en gång till med granskarens fel i uppdraget. Koden granskas igen innan något läggs in.',
           'vid_nej', 'Delen står kvar stoppad och Zeus frågar inte igen om den. Att hoppa över delen eller stoppa planen gör du i Styrning.')
    from zeus_byggorder o join board_projects bp on bp.id = o.project_id
   where o.id = p_order
$fn$$e6$;
  for r in select * from (values
    ('public.zeus_sakfel_kvar_508(uuid)', '81aac15363a85aed901e09cfcc4a1105'),
    ('public.zeus_sakfel_till_agaren_508()', '7557a3da9de466355843e1ef66554e09'),
    ('public.zeus_omstart_hinder_513(uuid)', '184310a061f4a33554442ab4b7c78e0a'),
    ('public.zeus_omstart_mal_513(text,text,text,text)', '5f7e6398e156f5f4174d06efbbedccc8'),
    ('public.zeus_omstart_senast_513(text)', '8cf7dd78438b6366ba167c046ca8ff3d'),
    ('public.zeus_omstart_text_513(uuid)', '22a800d3713c13b5c6ededea75d96216')) v(fn, summa) loop
    if to_regprocedure(r.fn) is null or md5(pg_get_functiondef(to_regprocedure(r.fn))) <> r.summa then
      raise exception '515: fick inte den tidigare versionen av %', r.fn;
    end if;
  end loop;
  drop function public.zeus_selftest_omstart_k1_515();
  drop function public.zeus_stoppinstallning_515(text);
  drop function public.zeus_stoppkalla_515(text);
  drop function public.zeus_stoppfel_515(text);
end $ater515$;
