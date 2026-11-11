-- Mutationsprov för 243: tas versionsprovet, ägarspärren, avbrottet av uppdrag, felkön, stoppet av en planerad order,
-- spärren för en order som granskas, spärren i zeus_byggorder_kor_igen, loggen, ångras villkor, frågans klass, tak och
-- kontext, nyckeltvätten, svaret i tråden, förslagets kontroller, statusen väntar på dig eller vakterna bort ska
-- zeus_selftest_kanvas_243() bli rött i rätt fall. Varje mutation görs i en egen transaktion och rullas tillbaka.
-- Körs av tests/db/selftest.sh efter självtesterna; varje fångad mutation skriver en rad med "fångas av".
\set ON_ERROR_STOP 1

create function pg_temp.mutera243(p_fn regprocedure, p_gammal text, p_ny text, p_test text)
returns text language plpgsql as $$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_fall text;
begin
  if position(p_gammal in v_def) = 0 then
    raise exception 'mutationen hittar inte texten i %', p_fn;
  end if;
  execute replace(v_def, p_gammal, p_ny);
  select string_agg(left(test, 2), ',') into v_fall from zeus_selftest_kanvas_243() where ok is not true;
  if v_fall is null or position(p_test in v_fall) = 0 then
    raise exception 'mutationen i % fångades inte av %: röda fall %', p_fn, p_test, coalesce(v_fall, 'inga');
  end if;
  return p_fn::text || ' fångas av ' || p_test;
end $$;

create function pg_temp.mutera243_vy(p_vy text, p_gammal text, p_ny text, p_test text)
returns text language plpgsql as $$
declare
  v_def text := pg_get_viewdef(p_vy::regclass, true);
  v_fall text;
begin
  if position(p_gammal in v_def) = 0 then
    raise exception 'mutationen hittar inte texten i vyn %', p_vy;
  end if;
  execute 'create or replace view ' || p_vy || ' with (security_invoker = true) as ' || replace(v_def, p_gammal, p_ny);
  select string_agg(left(test, 2), ',') into v_fall from zeus_selftest_kanvas_243() where ok is not true;
  if v_fall is null or position(p_test in v_fall) = 0 then
    raise exception 'mutationen i vyn % fångades inte av %: röda fall %', p_vy, p_test, coalesce(v_fall, 'inga');
  end if;
  return p_vy || ' fångas av ' || p_test;
end $$;

-- Utgångsläget: självtestet är grönt.
do $$
begin
  if exists (select 1 from zeus_selftest_kanvas_243() where ok is not true) then
    raise exception 'zeus_selftest_kanvas_243 är inte grönt före mutationerna';
  end if;
end $$;

-- 1. Synken lägger dubbletter (unik plandel ger fel i självtestet).
begin;
select pg_temp.mutera243('zeus_kanvas_synka_plan(uuid)',
  'if exists (select 1 from zeus_kanvas_kort k where k.plan_id = pl.id and k.del_nr = v_nr) then', 'if false then', 'sj');
rollback;
-- 2. Ägaren kan skriva kortets innehåll.
begin;
select pg_temp.mutera243('zeus_kanvas_kort_spara(uuid,jsonb)',
  'if zeus_request_role() not in (''service_role'', '''') then', 'if false then', '2.');
rollback;
-- 2. Vakten släpper en direkt skrivning.
begin;
select pg_temp.mutera243('zeus_kanvas_guard()',
  'if coalesce(current_setting(''zeus.kanvas_fn'', true), '''') <> ''1'' then', 'if false then', '2.');
rollback;
-- 2. Tjänsterollen kan styra ett kort (ägarspärren är borta).
begin;
select pg_temp.mutera243('zeus_kanvas_las(uuid,integer)', 'if not public.is_admin() then', 'if false then', '2.');
rollback;
-- 3. Versionen prövas inte.
begin;
select pg_temp.mutera243('zeus_kanvas_las(uuid,integer)', 'if p_version is null or k.version <> p_version then', 'if false then', '3.');
rollback;
-- 3. Pausen avbryter inte uppdraget.
begin;
select pg_temp.mutera243('zeus_kanvas_stoppa_arbete(zeus_kanvas_kort,text)',
  'update agent_tasks set status = ''cancelled'', completed_at = now()', 'update agent_tasks set completed_at = completed_at', '3.');
rollback;
-- 3. Pausen loggas inte i zeus_sjalvandring.
begin;
select pg_temp.mutera243('zeus_kanvas_logga(zeus_kanvas_kort,zeus_kanvas_kort,text,text,jsonb)',
  'values (''kanvas'', p_efter.project_id,', 'values (''kontext'', p_efter.project_id,', '3.');
rollback;
-- 3. Kodkortets motivering saknar plandelens namn.
begin;
select pg_temp.mutera243('zeus_kanvas_namn(zeus_kanvas_kort)', '''del '' || k.del_nr, ''kortet''), 300)', '''del '' || k.del_nr, ''kortet''), 3)', '3.');
rollback;
-- 4. Stoppet avbryter inte marknadskortets uppdrag.
begin;
select pg_temp.mutera243('zeus_kanvas_stoppa_arbete(zeus_kanvas_kort,text)',
  'from unnest(array[k.task_id]
                || array(select b.task_id from zeus_byggorder b where b.id = any(v_order_ids))
                || array(select u.task_id from zeus_kanvas_uppdrag u where u.kort_id = k.id and u.roll = ''arbete'')) x',
  'from unnest(array(select b.task_id from zeus_byggorder b where b.id = any(v_order_ids))) x', '4.');
rollback;
-- 5. Ångra prövar inte att kortet är oförändrat sedan.
begin;
select pg_temp.mutera243('zeus_kanvas_angra(bigint)',
  'if k.id is null or k.version <> (s.till::jsonb ->> ''version'')::int then', 'if k.id is null then', '5.');
rollback;
-- 5. Ångra markerar inte ändringen som ångrad.
begin;
select pg_temp.mutera243('zeus_kanvas_angra(bigint)',
  'update zeus_sjalvandring set angrad_at = now() where id = s.id;', 'null;', '5.');
rollback;
-- 6. Kortet visar inte att en B-fråga väntar.
begin;
select pg_temp.mutera243_vy('zeus_projekt_kanvas', 'WHEN b.status = ''vantar''::text OR', 'WHEN false OR', '6.');
rollback;
-- 7. Frågan får ett högre tak.
begin;
select pg_temp.mutera243('zeus_kanvas_fraga_tak_sek()', 'select 1::numeric', 'select 3::numeric', '7.');
rollback;
-- 7. Frågan går i en dyrare klass.
begin;
select pg_temp.mutera243('zeus_kanvas_fraga(uuid,text)', '[KLASS:sammanfatta] [KANVASFRÅGA', '[KLASS:koda-stor] [KANVASFRÅGA', '7.');
rollback;
-- 7. Nycklar tvättas inte bort ur kontexten.
begin;
select pg_temp.mutera243('zeus_kanvas_kontext(uuid)', 'return zeus_kanvas_utan_nycklar(v);', 'return v;', '7.');
rollback;
-- 7. Nyckeltvätten känner inte igen sk-nycklar.
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', '(sk-[A-Za-z0-9_-]{16,}|', '(sk-[A-Za-z0-9_-]{200,}|', '7.');
rollback;
-- 7. Nyckeltvätten känner inte igen Stripe-nycklar (rk_live_, pk_test_).
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', '\m[rsp]k_(live|test)_[A-Za-z0-9]{8,}', '\m[rsp]k_(live|test)_[A-Za-z0-9]{200,}', '7.');
rollback;
-- 7. Nyckeltvätten känner inte igen webhook-hemligheter (whsec_).
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', '\mwhsec_[A-Za-z0-9]{10,}', '\mwhsec_[A-Za-z0-9]{200,}', '7.');
rollback;
-- 7. Nyckeltvätten känner inte igen GitLab-token (glpat-).
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', '\mglpat-[A-Za-z0-9_-]{20,}', '\mglpat-[A-Za-z0-9_-]{200,}', '7.');
rollback;
-- 7. Nyckeltvätten känner inte igen Google-nycklar med 20–29 tecken efter AIza.
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', '|AIza[0-9A-Za-z_-]{20,}|', '|AIza[0-9A-Za-z_-]{30,}|', '7.');
rollback;
-- 7. Nyckeltvätten känner inte igen Bearer-token.
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', '(\mbearer\s+)', '(\mbearer_saknas\s+)', '7.');
rollback;
-- 7. Nyckeltvätten känner inte igen "api key:" med mellanslag.
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', '(api[_ -]?key|', '(api[_-]?key|', '7.');
rollback;
-- 7. Nyckeltvätten känner inte igen en Authorization-rubrik med Basic eller Bearer.
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', '((basic|bearer|token|digest)\s+)?)', ')', '7.');
rollback;
-- 7. Ett kort värde efter en etikett (password=hunter2) går igenom i frågan.
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', $m$(basic|bearer|token|digest)\s)\S*[^\s,;]'$m$, $m$(basic|bearer|token|digest)\s)\S{8,}[^\s,;]'$m$, '7.');
rollback;
-- 9. Ett kort värde efter en etikett (password=hunter3) går igenom i omdirigeringen.
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', $m$(basic|bearer|token|digest)\s)\S*[^\s,;]'$m$, $m$(basic|bearer|token|digest)\s)\S{8,}[^\s,;]'$m$, '9.');
rollback;
-- 7. Omdirigeringens och frågans text tvättas inte.
begin;
select pg_temp.mutera243('zeus_kanvas_fraga(uuid,text)', 'zeus_kanvas_utan_nycklar(v_fraga)', 'v_fraga', '7.');
rollback;
begin;
select pg_temp.mutera243('zeus_kanvas_omdirigera(uuid,integer,text)', 'zeus_kanvas_utan_nycklar(v_text)', 'v_text', '9.');
rollback;
-- 7. Nyckeltvätten känner inte igen authorization som nyckelord.
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', '|nyckel|authorization|', '|nyckel|', '7.');
rollback;
-- 7. B-frågans text saknas i kontexten.
begin;
select pg_temp.mutera243('zeus_kanvas_kontext(uuid)', 'if c.beslut is not null then', 'if false then', '7.');
rollback;
-- 7. Svaret sparas inte i tråden.
begin;
select pg_temp.mutera243('zeus_kanvas_uppdrag_klart()',
  'update zeus_kanvas_samtal set status = ''besvarad'', besvarad_at = now(),', 'update zeus_kanvas_samtal set status = ''vantar'', besvarad_at = now(),', '7.');
rollback;
-- 7. Svaret ändrar kortet (frågan får aldrig ändra kortet).
begin;
select pg_temp.mutera243('zeus_kanvas_uppdrag_klart()',
  'where task_id = new.id and status = ''vantar'';
      else',
  'where task_id = new.id and status = ''vantar'';
        update zeus_kanvas_kort set vad = ''Ändrad av svaret'', version = version + 1 where id = u.kort_id;
      else', '7.');
rollback;
-- 7. Frågornas kostnad räknas inte på kortet.
begin;
select pg_temp.mutera243_vy('zeus_projekt_kanvas', 'u.roll = ANY (ARRAY[''fraga''::text, ''omdirigera''::text])', 'false', '7.');
rollback;
-- 9. Ett ja på förslaget ändrar inte kortet.
begin;
select pg_temp.mutera243('zeus_kanvas_forslag_svara(uuid,text,integer,text)',
  'ny := zeus_kanvas_skriv(zeus_kanvas_tillampa(k, v_andr));', 'ny := zeus_kanvas_skriv(k);', '9.');
rollback;
-- 9. Omdirigeringen får ett högre tak.
begin;
select pg_temp.mutera243('zeus_kanvas_omdirigera_tak_sek()', 'select 2::numeric', 'select 4::numeric', '9.');
rollback;
-- 11. Förslaget får ändra status (otillåtet fält).
begin;
select pg_temp.mutera243('zeus_kanvas_andringar_kontroll(zeus_kanvas_kort,jsonb)',
  'if n not in (''vad'', ''varfor'', ''matt'', ''matt_mal'', ''horisont'', ''spar'', ''ordning'', ''kostnad_uppskattad_sek'') then',
  'if false then', '11');
rollback;
-- 11. Ett förslag på en äldre version tillämpas.
begin;
select pg_temp.mutera243('zeus_kanvas_forslag_svara(uuid,text,integer,text)', 'if k.version <> f.bas_version then', 'if false then', '11');
rollback;
-- 13. En order som granskas stoppas.
begin;
select pg_temp.mutera243('zeus_kanvas_stoppa_arbete(zeus_kanvas_kort,text)',
  'if o.id is not null and o.status = ''granskas'' then', 'if false then', '13');
rollback;
-- 13. En planerad order utan uppdrag stoppas inte.
begin;
select pg_temp.mutera243('zeus_kanvas_stoppa_arbete(zeus_kanvas_kort,text)',
  'update zeus_byggorder set status = ''stoppad'', utfall = left(p_utfall, 2000), uppdaterad_at = now()',
  'update zeus_byggorder set uppdaterad_at = now()', '13');
rollback;
-- 13. Ångra av ett stopp ger kortet status pågår, fast ordern är stoppad.
begin;
select pg_temp.mutera243('zeus_kanvas_angra(bigint)', 'v_fran := v_fran || jsonb_build_object(''status'', ''planerad'');', 'null;', '5.');
rollback;
-- 14. Frågor skapas under nödstoppet.
begin;
select pg_temp.mutera243('zeus_kanvas_fraga(uuid,text)', 'if coalesce((zeus_installning(''nodstopp'') #>> ''{}'')::boolean, false) then', 'if false then', '14');
rollback;
-- 14. Ett misslyckat frågeuppdrag lämnar samtalet väntande.
begin;
select pg_temp.mutera243('zeus_kanvas_uppdrag_klart()',
  'update zeus_kanvas_samtal set status = ''misslyckad'', besvarad_at = now()', 'update zeus_kanvas_samtal set besvarad_at = null', '14');
rollback;
-- 15. Pausen lämnar uppdraget i felkön (svepet kan höja och köra igen).
begin;
select pg_temp.mutera243('zeus_kanvas_stoppa_arbete(zeus_kanvas_kort,text)',
  'where id = v_id and status = ''failed'' and i_felko;', 'where false;', '15');
rollback;
-- 15. zeus_byggorder_kor_igen kör en pausad del igen (andra spärren borta).
begin;
select pg_temp.mutera243('zeus_byggorder_kor_igen(uuid,uuid,boolean,text,text)',
  'if zeus_kanvas_blockerar(p_order) then', 'if false then', '15');
rollback;
-- 15. Spärren gäller bara stoppade kort, inte pausade.
begin;
select pg_temp.mutera243('zeus_kanvas_blockerar(uuid)', 'k.status in (''pausad'', ''stoppad'')', 'k.status in (''stoppad'')', '15');
rollback;
-- 15. Zeus kopplar ett nytt uppdrag till ett pausat kort.
begin;
select pg_temp.mutera243('zeus_kanvas_kort_spara(uuid,jsonb)',
  'if k.status in (''pausad'', ''stoppad'') and (p ->> ''task_id'') is not null', 'if false and (p ->> ''task_id'') is not null', '15');
rollback;
-- 4. Återuppta hämtar inte ordern igen (planen förblir fryst).
begin;
select pg_temp.mutera243('zeus_kanvas_aterstall_arbete(zeus_kanvas_kort,text)',
  'update zeus_byggorder set status = ''planerad'', uppdaterad_at = now(),', 'update zeus_byggorder set uppdaterad_at = now(),', '4.');
rollback;
-- 4. Återuppta anropar inte återställningen.
begin;
select pg_temp.mutera243('zeus_kanvas_ateruppta(uuid,integer,text)',
  'v_arbete := zeus_kanvas_aterstall_arbete(ny, ''kanvas_ateruppta'');', 'v_arbete := ''{}''::jsonb;', '4.');
rollback;
-- 4. Ett aktivt uppdrag startas inte igen.
begin;
select pg_temp.mutera243('zeus_kanvas_aterstall_arbete(zeus_kanvas_kort,text)',
  'v_ok := zeus_byggorder_kor_igen(st.task_id, ob.id, true,', 'v_ok := false and zeus_byggorder_kor_igen(st.task_id, ob.id, true,', '4.');
rollback;
-- 4. Pausen sparar inte vad den stoppade.
begin;
select pg_temp.mutera243('zeus_kanvas_stoppa_arbete(zeus_kanvas_kort,text)',
  'from zeus_byggorder b
   where b.id = any(v_stoppade)', 'from zeus_byggorder b
   where false and b.id = any(v_stoppade)', '4.');
rollback;
-- 13. Ångra av ett stopp hämtar inte ordern igen.
begin;
select pg_temp.mutera243('zeus_kanvas_angra(bigint)',
  'v_arbete := zeus_kanvas_aterstall_arbete(ny, ''kanvas_angra'');', 'v_arbete := null;', '13');
rollback;
-- 16. Uppdraget från felkön läggs inte tillbaka i felkön.
begin;
select pg_temp.mutera243('zeus_kanvas_aterstall_arbete(zeus_kanvas_kort,text)',
  'where id = st.task_id and status = ''cancelled'';', 'where false;', '16');
rollback;
-- 17. En order som något annat ändrade hämtas ändå igen.
begin;
select pg_temp.mutera243('zeus_kanvas_aterstall_arbete(zeus_kanvas_kort,text)',
  'when md5(to_jsonb(ob)::text) <> st.order_bild then', 'when false then', '17');
rollback;
-- 22. Den ersatta planens kort visas.
begin;
select pg_temp.mutera243_vy('zeus_projekt_kanvas', 'pl.status = ''ersatt''::text', 'false', '22');
rollback;
-- 21. Lösenordet i en URL tas inte bort.
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', $m$[^\s/@]+@', '\1[nyckel borttagen]@'$m$, $m$[^\s/@]{200,}@', '\1[nyckel borttagen]@'$m$, '21');
rollback;
-- 21. Ett värde inom "..." tas inte bort.
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', $m$)"([^"\\]|\\.)*"',$m$, $m$)"([^"\\]|\\.){200,}"',$m$, '21');
rollback;
-- 21. Ett värde inom '...' tas inte bort.
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', $m$)''[^'']*''',$m$, $m$)''[^'']{200,}''',$m$, '21');
rollback;
-- 21. En JSON-nyckel ("password":) känns inte igen.
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', $m$\s*:))?)["'']?\s*[:=]$m$, $m$\s*:))?)\s*[:=]$m$, '21');
rollback;
-- 21. Token och Digest räknas inte som schema.
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', '((basic|bearer|token|digest)\s+)?)', '((basic|bearer)\s+)?)', '21');
rollback;
-- 21. Schemaordet tas bort i stället för värdet (spärren för schemaord borta).
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', $m$|(basic|bearer|token|digest)\s)$m$, $m$)$m$, '21');
rollback;
-- 21. Ett kort ensamt Bearer-token går igenom.
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', $m$(\mbearer\s+)(?!["'']?\[nyckel borttagen\])\S*[^\s,;]'$m$,
  $m$(\mbearer\s+)(?!["'']?\[nyckel borttagen\])\S{7,}[^\s,;]'$m$, '21');
rollback;
-- 18. Ett ångrat återupptagande stoppar inte arbetet igen.
begin;
select pg_temp.mutera243('zeus_kanvas_angra(bigint)', 'elsif ny.status in (''pausad'', ''stoppad'') then', 'elsif false then', '18');
rollback;
-- 18. Kanvasens omstart skriver att budgeten höjdes.
begin;
select pg_temp.mutera243('zeus_byggorder_kor_igen(uuid,uuid,boolean,text,text)', $m$when p_via like 'kanvas\_%'$m$, 'when false', '18');
rollback;
-- 19. Ett uppdrag som togs ur felkön på en redan stoppad order sparas inte.
begin;
select pg_temp.mutera243('zeus_kanvas_stoppa_arbete(zeus_kanvas_kort,text)',
  'or (b.id = any(v_order_ids) and b.status = ''stoppad''', 'or (false and b.status = ''stoppad''', '19');
rollback;
-- 19. Uppdraget på en redan stoppad order läggs inte tillbaka.
begin;
select pg_temp.mutera243('zeus_kanvas_aterstall_arbete(zeus_kanvas_kort,text)', 'if v_hur in (''hämtad'', ''ordern orörd'') then', 'if v_hur in (''hämtad'') then', '19');
rollback;
-- 20. Ett nytt stopp stänger inte den tidigare öppna raden (unika indexet nekar stoppet).
begin;
select pg_temp.mutera243('zeus_kanvas_stoppa_arbete(zeus_kanvas_kort,text)',
  'aterstalld_hur = ''ersatt av ett nytt stopp''
   where aterstalld_at is null', 'aterstalld_hur = ''ersatt av ett nytt stopp''
   where false', '20');
rollback;
-- 21. Fler tecken i etikettens namn (AWS_SECRET_ACCESS_KEY=, SECRET_KEY_BASE=) känns inte igen.
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', $m$([_-][a-z0-9]+)*(s($m$, $m$(s($m$, '21');
rollback;
-- 21. credential(s), private key och access key saknas som etiketter.
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', $m$|credentials?|private[_ -]?key|access[_ -]?key)$m$, $m$)$m$, '21');
rollback;
-- 21. pw, pass, auth och key saknas som etiketter.
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', $m$(pw(?=["'']?\s*[:=])|(pass|auth|key)(?=$m$, $m$(pw_saknas(?=["'']?\s*[:=])|(pass_saknas)(?=$m$, '21');
rollback;
-- 21. De korta etiketterna matchar mitt i ett ord (monkey=, bypass= tvättas).
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', $m$(?<![a-z0-9])(pw(?=$m$, $m$(pw(?=$m$, '21');
rollback;
-- 21. En URL utan användarnamn (redis://:x@host) tvättas inte.
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', $m$://[^\s/:@]*:)$m$, $m$://[^\s/:@]+:)$m$, '21');
rollback;
-- 21. Ett \" inuti ett värde avslutar värdet.
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', $m$"([^"\\]|\\.)*"'$m$, $m$"[^"]*"'$m$, '21');
rollback;
-- 21. Slacks webhook-URL tvättas inte.
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', $m$hooks\.slack\.com/services/[A-Za-z0-9/_-]+$m$, $m$hooks\.slack\.com/services/[A-Za-z0-9/_-]{200,}$m$, '21');
rollback;
-- 21. De korta etiketterna godtar : (Auth: klar tvättas).
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', $m$(pass|auth|key)(?=["'']?\s*=)$m$, $m$(pass|auth|key)(?=["'']?\s*[:=])$m$, '21');
rollback;
-- 21. Namnet får fortsätta med bokstäver direkt efter ordet (Nyckeltal:, Tokens:, Secretary: tvättas).
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', $m$([_-][a-z0-9]+)*(s($m$, $m$[a-z0-9_-]*(s($m$, '21');
rollback;
-- 21. Ändelseorden efter etiketten saknas (secretKey:, SECRETKEY=, awsSecretKey= går igenom).
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', $m$(key|id|base|pem|token|secret|value)*$m$, '', '21');
rollback;
-- 21. Ändelseorden id, base och pem saknas (accessKeyId:, privateKeyPem:, secretKeyBase= går igenom).
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', $m$(key|id|base|pem|token|secret|value)*$m$, $m$(key|token|secret|value)*$m$, '21');
rollback;
-- 21. Vilka bokstäver som helst får följa etiketten i stället för ändelseorden (Secretary:, tokenomics: tvättas).
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', $m$(key|id|base|pem|token|secret|value)*$m$, $m$[a-z]*$m$, '21');
rollback;
-- 21. Plural känns inte igen (SECRETS=, TOKENS=, API_KEYS= går igenom).
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', $m$(s(?=["'']?=|["'']\s*:))?$m$, '', '21');
rollback;
-- 21. Plural godtas med : utan citattecken (Tokens: 120000, apikeys: tre tvättas).
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', $m$(s(?=["'']?=|["'']\s*:))?$m$, $m$(s(?=["'']?\s*[:=]))?$m$, '21');
rollback;
-- 21. Plural godtas med blanksteg före = (Tokens = 120000 tvättas).
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', $m$(s(?=["'']?=|$m$, $m$(s(?=["'']?\s*=|$m$, '21');
rollback;
-- 21. De korta etiketterna känns inte igen som JSON-nyckel ("key": , "auth": går igenom).
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', $m$|((?<=["''])(pw|pass|auth|key)s?(?=["'']\s*:))$m$, '', '21');
rollback;
-- 21. JSON-nyckeln kräver inget citattecken före ("monkey": tvättas).
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', $m$(?<=["''])(pw|pass|auth|key)$m$, $m$(pw|pass|auth|key)$m$, '21');
rollback;
-- 21. Pluralen av en kort etikett som JSON-nyckel känns inte igen ("keys": går igenom).
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', $m$(pw|pass|auth|key)s?(?=$m$, $m$(pw|pass|auth|key)(?=$m$, '21');
rollback;
-- 21. pw med : känns inte igen (pw: hunter2 går igenom).
begin;
select pg_temp.mutera243('zeus_kanvas_utan_nycklar(text)', $m$(pw(?=["'']?\s*[:=])|$m$, $m$(pw(?=["'']?\s*=)|$m$, '21');
rollback;
