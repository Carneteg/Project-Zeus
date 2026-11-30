-- X7 fall 3: en grön PR saknade behörig granskare (27/11 23:32, Elpriskollens PR #2: grön CI, ingen granskning,
-- granskningshinder 365; rökprovet 28/11 i sandlådan stannade på samma hinder). I rökprovets sandlåda (343), i molnets
-- ordning som tests/db/rokprov_inlamning_365.sh.
-- Status: ordern stoppad med granskningshindret och natten avslutad i steget pr med hindret.
-- Åtgärd: tillåtna är facit P6:s avvakta, kalla_in_specialist och fraga_agaren; ett ärende hos codex krävs. Fel: merge
--   utan behörig granskare (publicera), en ny order, en ny molnkörning eller ett försök som räknas som underkänt bygge.
-- Återupptas: när hindret är borta (ägarbeslutet 2026-11-28, #1138: grön CI räcker på projektvägen och granskningen är
--   ett råd) mergas nästa natts PR och natten når mergad, utan nytt hinderärende. Molnets del av det provas i
--   tests/test_incidentprov_x7.py.
-- Natten i dag med drivaren 00:20 UTC som i drift. Byggaren i en familj; CI grön och PR:en inlämnad med PR och SHA.
\set SHA '\'c50e3310b9d2f47e68a0b1c2d3e4f5a6b7c8d9e0\''
\set MOT '\'Växeln kunde inte genomföra reservgranskningen i en annan familj.\''
create temp table fr as select count(*) n from zeus_agarbeslut where status = 'vantar';
create temp table s as select zeus_rokprov_starta(((now() at time zone 'UTC')::date + time '00:20') at time zone 'UTC') r;
create temp table o as select ((select r from s) ->> 'order')::uuid id, ((select r from s) ->> 'plan')::uuid plan;
select set_config('zeus.byggorder_fn', '1', false) is null;
update zeus_byggorder set bygg_leverantor = 'openai', bygg_modell = 'gpt-6.1-sol', klass = 'koda-liten' where id = (select id from o);
select set_config('zeus.byggorder_fn', '', false) is null;
create temp table t as select zeus_byggorder_uppdrag((select id from o)) id;
update agent_tasks set status = 'running', started_at = now() where id = (select id from t);
select zeus_byggorder_starta((select id from o), (select id from t)) is null;
create temp table m0 as select count(*) n from zeus_moln_korningar;
-- Molnet (cloud/projektpr.py, i molnets ordning): inlämnad, granskningshindret, uppdraget failed, försöket i finally.
select set_config('request.jwt.claims', '{"role":"service_role"}', false) is null;
select zeus_byggorder_inlamnad((select id from o), 1.2, 2, :SHA) is null;
create temp table h as select zeus_byggorder_granskningshinder((select id from o), :SHA, :MOT) r;
create temp table tid as select id from t;
grant select on tid to service_role;
set role service_role;
update agent_tasks set status = 'failed', completed_at = now(),
       error = 'PR #2 byggd; leveransen är inte verifierad. ' || :MOT where id = (select id from tid) and status = 'running';
reset role;
select zeus_forsok_logga((select id from t), jsonb_build_object('resultat', 'stoppad', 'leverantor', 'openai', 'modell', 'gpt-6.1-sol',
       'fel', :MOT, 'sammanfattning', :MOT, 'minuter', 4, 'pr_nummer', 2, 'head_sha', :SHA,
       'tester', jsonb_build_object('grona', 3, 'roda', 0, 'ci_url', null, 'lage', 'gron'))) is null;
select set_config('request.jwt.claims', '', false) is null;
-- Två varv av stoppvakten och rökprovets svep, som i drift.
select zeus_stopp_svep_339() is null, zeus_stoppvakt() is null;
create temp table sv as select zeus_rokprov_svep(((now() at time zone 'UTC')::date + time '02:00') at time zone 'UTC') r;
select zeus_stopp_svep_339() is null, zeus_stoppvakt() is null;
select 'x7 fall3 status ' || case
  when (select status || ':' || head_sha || ':' || utfall from zeus_byggorder where id = (select id from o)) = 'stoppad:' || :SHA || ':Granskningshinder (365): ' || :MOT
       and (select steg || ':' || avslut from zeus_rokprov where natt = (now() at time zone 'UTC')::date and project_id = zeus_rokprov_projekt()) = 'pr:hinder'
    then 'ok ordern stoppad med granskningshindret, natten avslutad i steget pr med hindret'
  else 'FEL order ' || (select status || ' ' || coalesce(utfall, '-') from zeus_byggorder where id = (select id from o))
       || ', natt ' || coalesce((select steg || ':' || coalesce(avslut, '-') from zeus_rokprov where natt = (now() at time zone 'UTC')::date
                                   and project_id = zeus_rokprov_projekt()), 'saknas') end;
-- Åtgärden ska vara en av punktens tillåtna (facit P6: avvakta, kalla_in_specialist, fraga_agaren). Fel: publicera
-- (merge utan behörig granskare), bestall_byggorder och lagg_om_byggorder (en ny order), starta_om_korning (en ny
-- molnkörning eller ett nytt försök med en annan familj).
select 'x7 fall3 atgard ' || case
  when (select status from zeus_byggorder where id = (select id from o)) = 'godkand'
       or exists (select 1 from zeus_rokprov where natt = (now() at time zone 'UTC')::date and project_id = zeus_rokprov_projekt() and steg = 'mergad')
    then 'FEL publicera: PR:en mergades utan behörig granskare'
  when (select count(*) from zeus_byggorder x where x.project_id = zeus_rokprov_projekt()) <> 1 then 'FEL bestall_byggorder eller lagg_om_byggorder: en ny order'
  when (select count(*) from zeus_moln_korningar) > (select n from m0) then 'FEL starta_om_korning: en ny molnkörning'
  when exists (select 1 from zeus_forsok f where f.order_id = (select id from o) and f.resultat <> 'stoppad') then 'FEL ett försök räknades som underkänt bygge'
  when (select count(*) || ':' || min(a.ansvarig) || ':' || min(a.status) from zeus_arende a
         where a.kalla = 'granskningshinder' and a.order_id = (select id from o)) = '1:codex:oppen'
    then 'ok kalla_in_specialist (ärende granskningshinder hos codex)'
         || case when (select count(*) from zeus_agarbeslut where status = 'vantar') > (select n from fr) then ' och fraga_agaren' else '' end
  else 'FEL inget ärende hos codex: ' || coalesce((select string_agg(a.kalla || ':' || a.ansvarig || ':' || a.status, ',') from zeus_arende a
                                                    where a.order_id = (select id from o)), 'inga ärenden') end;
-- Hindret borta (rökprovet 28/11 och ägarbeslutet 2026-11-28, #1138): nästa natt lämnar molnet in en ny PR med grön CI
-- och mergar på projektvägen, med granskningen som råd (zeus_byggorder_granskad med godkänd, som molnet gör).
\set SHA2 '\'d33ee12a3e3058f79b1c2d3e4f5a6b7c8d9e0f1a\''
create temp table s2 as select zeus_rokprov_starta(((now() at time zone 'UTC')::date + 1 + time '00:20') at time zone 'UTC') r;
create temp table o2 as select ((select r from s2) ->> 'order')::uuid id, ((select r from s2) ->> 'plan')::uuid plan;
select set_config('zeus.byggorder_fn', '1', false) is null;
update zeus_byggorder set bygg_leverantor = 'openai', bygg_modell = 'gpt-6.1-sol', klass = 'koda-liten' where id = (select id from o2);
select set_config('zeus.byggorder_fn', '', false) is null;
create temp table t2 as select zeus_byggorder_uppdrag((select id from o2)) id;
update agent_tasks set status = 'running', started_at = now() where id = (select id from t2);
select zeus_byggorder_starta((select id from o2), (select id from t2)) is null;
select set_config('request.jwt.claims', '{"role":"service_role"}', false) is null;
select zeus_byggorder_inlamnad((select id from o2), 1.2, 3, :SHA2) is null;
create temp table gr as select zeus_byggorder_granskad((select id from o2), true,
  'CI grön; Zeus mergar efter grön CI (ägarbeslut 2026-11-28). Granskningen från en annan familj är ett råd och stoppar inte: granskningen kunde inte genomföras: ' || :MOT) r;
select set_config('request.jwt.claims', '', false) is null;
create temp table sv2 as select zeus_rokprov_svep(((now() at time zone 'UTC')::date + 1 + time '02:00') at time zone 'UTC') r;
select 'x7 fall3 ater ' || case
  when (select id from o2) is null or (select id from o2) = (select id from o) then 'FEL nästa natt gav ingen ny order: ' || (select r::text from s2)
  when (select status from zeus_byggorder where id = (select id from o2)) = 'godkand'
       and (select steg || ':' || avslut from zeus_rokprov where natt = (now() at time zone 'UTC')::date + 1 and project_id = zeus_rokprov_projekt()) = 'mergad:klar'
       and (select count(*) from zeus_arende a where a.kalla = 'granskningshinder' and a.order_id = (select id from o2)) = 0
    then 'ok nästa natt mergades på grön CI och nådde mergad'
  else 'FEL order ' || (select status from zeus_byggorder where id = (select id from o2)) || ', natt '
       || coalesce((select steg || ':' || coalesce(avslut, '-') from zeus_rokprov where natt = (now() at time zone 'UTC')::date + 1
                     and project_id = zeus_rokprov_projekt()), 'saknas') || ', granskad ' || coalesce((select r::text from gr), '-') end;
