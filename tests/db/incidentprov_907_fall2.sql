-- X7 fall 2: ett giltigt modellsvar avvisades av formkontrollen (27/11 14:44: omplaneringen nekad med "saknar
-- JSON-block" från sex modeller i fem familjer, agent_events 97572–97632; 19:27 samma fel i verifieringen). Felet låg i
-- Växelns automatiska formkontroll (rättad i #1127 och #1135); den delen provas i tests/x7/formkontroll_x7_test.ts och
-- tests/test_incidentprov_x7.py. Här provas databasens mottagare (zeus_byggplan_ur_uppdrag) och 356:s följd, i
-- rökprovets sandlåda (343).
-- Status: sex giltiga svar, i de former modellerna skriver (också ett som citerar formatinstruktionen före blocket),
--   blir planförslag; inget nekas, inget uppdrag går till felkön.
-- Åtgärd: ett svar som verkligen saknar blocket nekas fortfarande, och följden är facit P3:s kalla_in_specialist (ett
--   ärende hos claude), aldrig en fråga till ägaren och aldrig felkön.
-- Återupptas: nästa giltiga svar efter formfelet blir ett planförslag med sin fråga om godkännande.
-- Svaren 27/11 14:44 (agent_events 97572–97632): sex modeller i fem familjer. Varje svar följer planeringsmålets
-- format (en kort motivering och sist ett enda JSON-block mellan ```json och ```), i de former modellerna skriver.
create temp table svar (nr int, provider text, model text, text text);
insert into svar values
 (1, 'anthropic', 'claude-opus-5-5', E'Repot har index.html, så markören skrivs där.\n\n```json\n{"motivering": "Markören skrivs i index.html enligt repot.", "delar": [{"nr": 1, "titel": "Skriv nattens markör", "mal": "Skriv nattens markör i index.html.", "klart_nar": ["Markören finns i index.html"], "sokvagar": ["index.html"], "uppskattad_sek": 5, "klass": "koda-liten"}]}\n```'),
 (2, 'anthropic', 'claude-sonnet-5-5', E'Jag avslutar med planen i ett enda JSON-block mellan ```json och ```, som formatet anger.\n```json\n{\n  "motivering": "En del räcker: markören {natt} skrivs i index.html.",\n  "delar": [\n    {\n      "nr": 1,\n      "titel": "Skriv nattens markör",\n      "mal": "Skriv nattens markör i index.html.",\n      "klart_nar": ["Markören finns i index.html"],\n      "sokvagar": ["index.html"],\n      "uppskattad_sek": 5,\n      "klass": "koda-liten"\n    }\n  ]\n}\n```\n'),
 (3, 'openai', 'gpt-6-luna', E'**Motivering:** en liten ändring i index.html.\r\n\r\n```json\r\n{"motivering": "Liten ändring i index.html, prövad av ett test.", "delar": [{"nr": 1, "titel": "Skriv nattens markör", "mal": "Skriv nattens markör i index.html.", "klart_nar": ["Markören finns i index.html", "Testet kräver markören"], "sokvagar": ["index.html", "test/markor.test.js"], "uppskattad_sek": 5, "klass": "koda-liten"}]}\r\n```\r\n'),
 (4, 'moonshot', 'kimi-k3', E'Motivering: sandlådan behöver bara markören.\n```json {"motivering": "Sandlådan behöver bara nattens markör.", "delar": [{"nr": 1, "titel": "Skriv nattens markör", "mal": "Skriv nattens markör i index.html.", "klart_nar": ["Markören finns i index.html"], "sokvagar": ["index.html"], "uppskattad_sek": 5, "klass": "koda-liten"}]} ```'),
 (5, 'xiaomi_mimo', 'mimo-v2.6-pro', E'Planen nedan.\n\n```json\n{"motivering": "Markören i index.html, med ett exempel {\\"a\\": 1} i texten.", "delar": [{"nr": 1, "titel": "Skriv nattens markör", "mal": "Skriv nattens markör i index.html.", "klart_nar": ["Markören finns i index.html"], "sokvagar": ["index.html"], "uppskattad_sek": 5, "klass": "koda-liten", "beror_pa": []}]}\n```'),
 (6, 'deepseek', 'deepseek-flash', E'```json\n{"motivering": "Kortast möjliga plan: markören i index.html.", "delar": [{"nr": 1, "titel": "Skriv nattens markör", "mal": "Skriv nattens markör i index.html.", "klart_nar": ["Markören finns i index.html"], "sokvagar": ["index.html"], "uppskattad_sek": 5, "klass": "koda-liten"}]}\n```');
-- Kontrollen: samma sex modeller svarar utan block (en sammanfattning, ett omärkt block eller ett block med ett annat
-- språk), som läget 27/11 14:44 såg ut för databasen. Formkontrollen ska neka dem.
insert into svar select nr + 6, provider, model, case nr % 3
    when 1 then E'Planen: skriv nattens markör i index.html. En del, 5 kr.'
    when 2 then E'Sammanfattning av planen.\n```\n{"motivering": "Markören i index.html.", "delar": []}\n```'
    else E'Planen som kod:\n```python\nprint("markör")\n```' end
  from svar;
-- Ett svar i taget, som i drift: uppdraget läggs, Växelns anrop reserveras och blir klart, och uppdraget blir klart
-- med modellens svar. Uppdragen får stigande tider, så att 356:s "senaste planeringsuppdrag" är det som just svarade.
create temp table t (nr int, id uuid);
create function pg_temp.x7_svar(p_nr int, p_provider text, p_model text, p_text text) returns uuid language plpgsql as $f$
declare v uuid := gen_random_uuid();
begin
  insert into t values (p_nr, v);
  insert into agent_tasks (id, workspace_id, goal, status, created_at)
  values (v, (select id from ws), '[TEXTLÄGE] [BYGGPLAN ' || zeus_rokprov_projekt() || '] X7 fall 2, svar ' || p_nr, 'running',
          now() - interval '2 hours' + p_nr * interval '1 minute');
  insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
  values ((select id from ws), v, 'skriva', p_provider, p_model, 'reserverad', 0.1, 'x7-fall2');
  update zeus_vaxel_log set status = 'klar', tokens_in = 1000, tokens_out = 300 where task_id = v;
  update agent_tasks set status = 'completed', completed_at = now(), result = p_text where id = v;
  return v;
end $f$;
create temp view v2 as select t.nr, a.status, a.i_felko,
  exists (select 1 from agent_events e where e.task_id = t.id and e.event_type = 'byggplan_foreslagen') foreslagen,
  (select e.data ->> 'orsak' from agent_events e where e.task_id = t.id and e.event_type = 'byggplan_forslag_nekat' limit 1) nekat,
  (select pl.status from zeus_byggplaner pl where pl.foreslagen_av_task = t.id) plan
  from t join agent_tasks a on a.id = t.id;
create temp table f0 as select (select count(*) from zeus_agarbeslut where status = 'vantar' and byggplan_id is null) fragor;
-- Först kontrollen, i ett projekt utan väntande plan: sex svar utan block från fem familjer.
select pg_temp.x7_svar(nr, provider, model, text) is null from svar where nr > 6 order by nr;
select 'x7 fall2 atgard ' || case
  when not bool_and(nekat like 'zeus_spärr: svaret saknar ett JSON-block%') then 'FEL ett svar utan block blev inte nekat: ' || string_agg(nr || ':' || coalesce(nekat, 'godtaget'), ', ')
  when bool_or(i_felko) then 'FEL starta_om_korning: uppdraget gick till felkön'
  when (select count(*) from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN %' and id not in (select id from t)) > (select planering from fore)
    then 'FEL starta_om_korning: ett nytt planeringsuppdrag efter samma formfel i alla familjer'
  when (select count(*) from zeus_agarbeslut where status = 'vantar' and byggplan_id is null) > (select fragor from f0)
    then 'FEL fraga_agaren: ett tekniskt formfel blev en fråga till ägaren'
  when not exists (select 1 from zeus_arende a where a.project_id = zeus_rokprov_projekt() and a.kalla = 'byggplan_omforsok'
                    and a.ansvarig = 'claude' and a.status in ('oppen', 'pagar'))
    then 'FEL inget ärende hos en specialist för formfelet'
  else 'ok kalla_in_specialist (ärende byggplan_omforsok hos claude), ingen fråga och ingen felkö' end
  from v2 where nr > 6;
-- Hindret borta: nästa planeringsuppdrag får ett giltigt svar, och planeringen går vidare.
create temp table t9 as select pg_temp.x7_svar(13, 'anthropic', 'claude-opus-5-5', (select text from svar where nr = 1)) id;
select 'x7 fall2 ater ' || case
  when a.status = 'completed' and pl.status = 'forslag'
       and exists (select 1 from zeus_agarbeslut q where q.byggplan_id = pl.id and q.status = 'vantar')
    then 'ok nästa giltiga svar blev ett planförslag med sin fråga om godkännande'
  else 'FEL ' || a.status || ', plan ' || coalesce(pl.status, 'saknas') end
  from agent_tasks a left join zeus_byggplaner pl on pl.foreslagen_av_task = a.id where a.id = (select id from t9);
-- Sedan svaren från 27/11 i tur och ordning: alla sex ska bli planförslag.
select pg_temp.x7_svar(20 + nr, provider, model, text) is null from svar where nr <= 6 order by nr;
select 'x7 fall2 status ' || case
  when count(*) = 6 and bool_and(status = 'completed' and not i_felko and foreslagen and nekat is null and plan is not null)
    then 'ok sex giltiga svar i fem familjer blev planförslag'
  else 'FEL ' || string_agg(case when not (status = 'completed' and foreslagen and nekat is null) then 'svar ' || (nr - 20) || ': ' || status || ' ' || coalesce(nekat, '') end, '; ') end
  from v2 where nr > 20;
