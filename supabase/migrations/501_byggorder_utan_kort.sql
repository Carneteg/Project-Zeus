-- 501: en stoppad byggorder blir inget kort hos ägaren; Zeus fortsätter själv (Tobias 2026-12-22 "bra! kör på de 3
-- ändringarna": tekniska stopp går till Claude, och knappar som inte gör något visas inte).
-- Bakgrund: kortet "Byggorder stoppad: ..." (185, 249) lovade "Zeus föreslår en ny version av byggplanen", men ingen kod
-- verkställer det ja:et. Kortet stoppade dessutom det Zeus annars gör själv: så länge det väntade eller var besvarat
-- lade 339 inget försök och 367 planerade inte om. Ett ja gav bara ett ärende hos Claude, ett nej lät delen ligga.
--
-- Efter 501 när en del stoppas:
--   * underkänd för gott (zeus_byggorder_granskad): inget kort. Stoppvakten (var tionde minut) tar delen: ett försök med en
--     annan modellfamilj (339), annars en ny planversion (367), annars ett ärende hos Claude. Planen godkänns som i dag:
--     av ägaren, eller av Zeus inom 426:s villkor (samma krav, inte dyrare, högst två i rad).
--     Omplaneringen väntar inte på dygnsspärren: stoppet loggas som byggarens stopp (424). Gäller stoppet tak, budget,
--     skydd eller förbedömning (426:s klasser) loggas det inte så, och ägarens spärrar i 339 och 426 gäller.
--   * miljöfel som inte kunde undersökas (zeus_miljo_stoppa_fraga): ett ärende hos Claude (339).
--     Finns ett försök kvar gör 339 det och stänger ärendet, annars planerar 367 om delen, en gång.
--   * samma order stoppas igen efter att ärendet stängts (höjd budget 229, släppt utredning 261): 339 och 367 känner igen
--     delen på det stängda ärendet och gör inget. Därför öppnas ett nytt ärende hos Claude (zeus_stopp_ater_501).
-- Pengar, konton och juridik ändras inte: budgetkort (229, 400), nycklar, plan-kort och 339:s egen fråga (vars ja
-- verkställs) ställs som förut.
--
-- Av de andra korten lovar bara skyddsregel (F36, zeus_byggorder_paus) att Claude gör något vid ett ja utan att någon får
-- veta det. Ett ja där öppnar nu ett ärende hos Claude; kortets status och svar rörs inte. Övriga tekniska kort går redan
-- till Claude (253, 404), eller har en egen verkställare.
--
-- Installationen stänger väntande kort av sorten "Byggorder stoppad" från Zeus som inaktuella. Besvarade kort rörs inte.
-- Källorna sparas i zeus_kalla_501; supabase/rollback/501_byggorder_utan_kort.sql återställer dem. Kör i en transaktion.

do $sparr501$
begin
  if to_regclass('public.zeus_kalla_501') is not null then
    raise exception '501: redan installerad';
  end if;
  if to_regprocedure('public.zeus_stopp_arende_339(uuid,text,text)') is null
     or to_regprocedure('public.zeus_stopp_omplanera_svep_367()') is null
     or to_regprocedure('public.zeus_arende_oppna(jsonb)') is null
     or to_regprocedure('public.zeus_tekniskt_stopp_svep_424()') is null then
    raise exception '501 kräver 253, 339, 367 och 424';
  end if;
end $sparr501$;

create table public.zeus_kalla_501(fn text primary key, fore text not null, efter text not null);
alter table public.zeus_kalla_501 enable row level security;
revoke all on public.zeus_kalla_501 from public, anon, authenticated, service_role;

-- Ett nytt ärende av typen hinder när orderns ärende redan är stängt; annars händer inget. Det stängda rörs inte.
create function public.zeus_stopp_ater_501(p_order uuid, p_orsak text) returns uuid
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  o zeus_byggorder;
  a zeus_arende;
begin
  select * into o from zeus_byggorder where id = p_order;
  select * into a from zeus_arende x
   where x.kalla = 'stoppad_del' and x.signatur = zeus_stopp_bunt_339(o.plan_id, o.del_nr) || ':' || o.id::text
   order by x.status in ('oppen', 'pagar') desc, x.skapad_at desc limit 1;
  if a.id is null or a.status in ('oppen', 'pagar') then
    return null;
  end if;
  return zeus_arende_oppna(jsonb_build_object(
    'klass', 'arbete', 'kalla', 'stoppad_del', 'signatur', a.signatur, 'ansvarig', 'claude', 'rubrik', a.rubrik,
    'beskrivning', left('Delen stoppades igen (501) efter att ärendet ' || a.id || ' stängdes. ' || coalesce(p_orsak, 'Okänd orsak.'), 4000),
    'nasta_atgard', 'Claude: Zeus gör ett försök med en annan modellfamilj (339) eller planerar om delen (367). Händer inget av det: föreslå en ny version av planen.',
    'project_id', o.project_id, 'order_id', o.id,
    'underlag', jsonb_build_object('migration', '501', 'typ', 'hinder', 'plan', o.plan_id, 'del_nr', o.del_nr, 'order', o.id,
                                   'fore', a.id, 'orsak', left(coalesce(p_orsak, ''), 1000))));
end $fn$;
revoke all on function public.zeus_stopp_ater_501(uuid, text) from public, anon, authenticated, service_role;

do $patch501$
declare
  f record;
  i int;
  def text;
  ny text;
begin
  for f in select fn, hash, array_agg(a order by nr) fore, array_agg(b order by nr) efter from (values
    (1, 'zeus_byggorder_granskad(uuid,boolean,text)', '1a696b46ee8c450ac979272811d242f2',
     $a$  -- Rättningarna är slut (eller budgeten räcker inte): delen stoppas och ägaren tillfrågas.
$a$,
     $b$  -- Rättningarna är slut (eller budgeten räcker inte): delen stoppas. 501: inget kort hos ägaren; stoppvakten gör ett
  -- försök med en annan modellfamilj (339), planerar om delen (367) eller lägger ett ärende hos Claude.
$b$),
    (2, 'zeus_byggorder_granskad(uuid,boolean,text)', '1a696b46ee8c450ac979272811d242f2',
     $a$  begin
    v_fraga := zeus_agarbeslut_skapa('ovrigt',
      left('Byggorder stoppad: ' || o.titel, 200),
      left('Del ' || o.del_nr || ' underkändes ' || (o.forsok + 1) || ' gånger. Senaste granskningen: ' || v_motiv, 4000),
      'Zeus föreslår en ny version av byggplanen för den här delen, som du godkänner.',
      'Delen ligger kvar stoppad. Inget mer byggs i projektet förrän du bestämmer något.',
      null, null, null, 'zeus');
  exception when others then
    v_fraga := null;  -- en redan öppen fråga räcker; stoppet står kvar ändå
  end;
$a$, $b$  -- 501: finns inget eget försök kvar (339) planeras delen om direkt, som vid byggarens stopp: 424:s händelse släpper
  -- dygnsspärren (zeus_nasta_plan_hinder) och gör att 339 aldrig frågar ägaren om delen (427). Tak, budget, skydd och
  -- förbedömning loggas inte så: 426 ska se dem.
  begin
    perform zeus_stopp_ater_501(o.id, 'Senaste granskningen: ' || v_motiv);
    if zeus_stopp_forsok_hinder_339(o.id) is not null
       and zeus_felsignatur(v_motiv) not in ('kostnadstak', 'tidstak', 'stegtak', 'budget', 'skyddsregel', 'forbedomning') then
      insert into agent_events (task_id, event_type, data)
      values (o.task_id, 'byggorder_tekniskt_stopp_424', jsonb_build_object('order', o.id, 'project_id', o.project_id,
              'plan_id', o.plan_id, 'del_nr', o.del_nr, 'forsok', o.forsok, 'via', 'granskning501', 'skal', left(v_motiv, 1000)));
    end if;
  exception when others then
    insert into agent_events (event_type, data)
    values ('stopp339_fel', jsonb_build_object('del', 'granskning501', 'order', o.id, 'kod', sqlstate, 'fel', left(sqlerrm, 300)));
  end;
$b$),
    (3, 'zeus_miljo_stoppa_fraga(uuid,text)', '4f1c65e467c0d35d99a650bde2effc4a',
     $a$  begin
    v_fraga := zeus_agarbeslut_skapa('ovrigt',
      left('Byggorder stoppad: ' || o.titel, 200),
      left('Del ' || o.del_nr || ' underkändes ' || (o.forsok + 1) || ' gånger. Senaste granskningen: ' || p_motiv, 4000),
      'Zeus föreslår en ny version av byggplanen för den här delen, som du godkänner.',
      'Delen ligger kvar stoppad. Inget mer byggs i projektet förrän du bestämmer något.',
      null, null, null, 'zeus');
  exception when others then
    v_fraga := null;  -- en redan öppen fråga räcker; stoppet står kvar ändå
  end;
$a$,
     $b$  -- 501: miljön, inte koden eller planen, stoppade delen: ett ärende hos Claude, aldrig ett kort hos ägaren. Typen är
  -- hinder: 339 gör då sitt försök om det finns kvar och stänger ärendet. Med tekniskt_fel låste 339 och 367 varandra.
  begin
    perform zeus_stopp_ater_501(o.id, 'Miljöfel som Zeus inte kunde undersöka (249): ' || coalesce(p_motiv, 'okänt fel'));
    perform zeus_stopp_arende_339(o.id, 'hinder',
      left('Miljöfel som Zeus inte kunde undersöka (249): ' || coalesce(p_motiv, 'okänt fel'), 1000));
  exception when others then
    insert into agent_events (event_type, data)
    values ('stopp339_fel', jsonb_build_object('del', 'miljo501', 'order', o.id, 'kod', sqlstate, 'fel', left(sqlerrm, 300)));
  end;
$b$),
    -- Självtesterna krävde kortet; nu kräver de att det inte finns.
    (4, 'zeus_fore253_selftest_byggorder()', '0935202ff1730b173b33b55698399287',
     $a$    test := 'högst två rättningar, sedan stopp och fråga till ägaren';$a$,
     $b$    test := 'högst två rättningar, sedan stopp utan kort hos ägaren (501)';$b$),
    (5, 'zeus_fore253_selftest_byggorder()', '0935202ff1730b173b33b55698399287',
     $a$          and fragor = 1;$a$, $b$          and fragor = 0;$b$),
    (6, 'zeus_fore261_selftest_nasta_atgard_251()', 'c8d0021bde23356893cc85650bafed68',
     $a$             or not exists (select 1 from zeus_agarbeslut a where a.status = 'vantar' and a.rubrik like 'Byggorder stoppad:%'
                              and a.forklaring like 'Del 1 underkändes 4 gånger%') then
            msg := 'en underkänd utredningsorder gav inte frågan: ' || r::text;$a$,
     $b$             or exists (select 1 from zeus_agarbeslut a where a.status = 'vantar' and a.rubrik like 'Byggorder stoppad:%'
                              and a.forklaring like 'Del 1 underkändes 4 gånger%') then
            msg := 'en underkänd utredningsorder stoppades inte utan kort: ' || r::text;$b$),
    (7, 'zeus_fore261_selftest_nasta_atgard_251()', 'c8d0021bde23356893cc85650bafed68',
     $a$en utredningsorder; underkänns den frågas ägaren och ingen ny order läggs'$a$,
     $b$en utredningsorder; underkänns den stoppas delen utan kort och ingen ny order läggs (501)'$b$)
    ) v(nr, fn, hash, a, b) group by fn, hash order by min(nr)
  loop
    def := pg_get_functiondef(('public.' || f.fn)::regprocedure);
    if md5(def) <> f.hash then
      raise exception '501: oväntad källa i % (%)', f.fn, md5(def);
    end if;
    ny := def;
    for i in 1..cardinality(f.fore) loop
      if cardinality(string_to_array(ny, f.fore[i])) <> 2 then
        raise exception '501: fel träffantal i % (byte %)', f.fn, i;
      end if;
      ny := replace(ny, f.fore[i], f.efter[i]);
    end loop;
    execute ny;
    insert into public.zeus_kalla_501 values (f.fn, def, md5(pg_get_functiondef(('public.' || f.fn)::regprocedure)));
  end loop;
end $patch501$;

-- Ett ja på en skyddsregels kort blir ett ärende hos Claude. Ett fel här stoppar aldrig svaret.
create function public.zeus_skyddsregel_ja_501() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $fn$
begin
  perform zeus_arende_oppna(jsonb_build_object(
    'klass', 'arbete', 'kalla', 'agarsvar', 'ansvarig', 'claude', 'project_id', new.project_id,
    'signatur', 'agarsvar501:' || new.id,
    'rubrik', left('Genomför ägarens ja: ' || new.rubrik, 200), 'beskrivning', left(new.forklaring, 4000),
    'nasta_atgard', left('Ägaren svarade ja. Kortet lovade: ' || new.vid_ja || ' Rekommendationen: ' || coalesce(new.rekommendation, 'saknas'), 1000),
    'underlag', jsonb_build_object('agarbeslut_id', new.id, 'fragat_av', new.fragat_av, 'migration', '501')));
  return null;
exception when others then
  insert into agent_events (event_type, data)
  values ('skyddsregel_ja_501_fel', jsonb_build_object('fraga', new.id, 'kod', sqlstate, 'fel', left(sqlerrm, 300)));
  return null;
end $fn$;
revoke all on function public.zeus_skyddsregel_ja_501() from public, anon, authenticated, service_role;
create trigger zeus_skyddsregel_ja_501 after update of status on public.zeus_agarbeslut
  for each row when (new.fragat_av = 'skyddsregel' and old.status = 'vantar' and new.status = 'ja')
  execute function public.zeus_skyddsregel_ja_501();

-- ---------------------------------------------------------------- kort som redan väntar
update public.zeus_agarbeslut
   set status = 'inaktuell', verkstalld_at = now(),
       resultat = 'Du behöver inte svara (501). Zeus provar en annan modell eller planerar om delen själv. En ny plan godkänns som vanligt.'
 where status = 'vantar' and svar is null and fragat_av = 'zeus' and rubrik like 'Byggorder stoppad: %';

create function public.zeus_selftest_byggorder_utan_kort_501()
returns table(test text, ok boolean, detalj text)
language plpgsql set search_path = public, pg_temp as $prov501$
declare
  prov boolean[] := array_fill(false, array[6]);
  k uuid; n uuid;
  v_fel text;
begin
  prov[1] := (select count(*) = 4 from zeus_kalla_501)
             and not exists (select 1 from zeus_kalla_501 q where md5(pg_get_functiondef(('public.' || q.fn)::regprocedure)) <> q.efter);
  prov[2] := (select count(*) = 2 from pg_proc p where p.pronamespace = 'public'::regnamespace
                and p.proname in ('zeus_byggorder_granskad', 'zeus_miljo_stoppa_fraga')
                and p.prosrc not like '%zeus_agarbeslut_skapa%');
  prov[3] := not exists (select 1 from zeus_agarbeslut where status = 'vantar' and fragat_av = 'zeus' and rubrik like 'Byggorder stoppad: %');
  begin  -- rullas tillbaka
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av)
      values ('ovrigt', 'Prov 501: ja', 'Prov 501: en skyddsregel stoppade delen.', 'Claude genomför rekommendationen.', 'Inget körs.', 'skyddsregel') returning id into k;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av)
      values ('ovrigt', 'Prov 501: nej', 'Prov 501: en skyddsregel stoppade delen.', 'Claude genomför rekommendationen.', 'Inget körs.', 'skyddsregel') returning id into n;
    update zeus_agarbeslut set status = 'ja' where id = k;
    update zeus_agarbeslut set status = 'nej' where id = n;
    prov[4] := exists (select 1 from zeus_arende where kalla = 'agarsvar' and signatur = 'agarsvar501:' || k
                         and ansvarig = 'claude' and klass = 'arbete' and status = 'oppen')
               and exists (select 1 from zeus_agarbeslut where id = k and status = 'ja')
               and exists (select 1 from zeus_agarbeslut where id = n and status = 'nej')
               and not exists (select 1 from zeus_arende where signatur = 'agarsvar501:' || n);
    raise exception using errcode = 'Z0501';
  exception
    when sqlstate 'Z0501' then null;
    when others then v_fel := sqlstate || ' ' || left(sqlerrm, 200);
  end;
  prov[5] := exists (select 1 from pg_trigger t where t.tgrelid = 'public.zeus_agarbeslut'::regclass
                       and t.tgname = 'zeus_skyddsregel_ja_501' and t.tgenabled = 'O');
  prov[6] := not exists (select 1 from pg_proc p cross join unnest(array['anon', 'authenticated', 'service_role']) r
                          where p.pronamespace = 'public'::regnamespace and p.proname ~ '_501$' and has_function_privilege(r, p.oid, 'execute'))
             and not has_table_privilege('authenticated', 'public.zeus_kalla_501', 'select');
  return query select u.i || '. ' || u.namn, coalesce(prov[u.i], false), case when u.i = 4 then v_fel end
    from unnest(array['de fyra källorna är 501:s', 'en stoppad byggorder skapar inget kort', 'inget kort av sorten väntar',
      'ett ja på en skyddsregels kort blir ett ärende, ett nej inget', 'triggern är på', 'rättigheter']) with ordinality u(namn, i);
end $prov501$;
revoke all on function public.zeus_selftest_byggorder_utan_kort_501() from public, anon, authenticated, service_role;

do $slut501$
declare r record;
begin
  for r in select * from public.zeus_selftest_byggorder_utan_kort_501() loop
    if r.ok is not true then
      raise exception '501: självtestet faller: % (%)', r.test, coalesce(r.detalj, '');
    end if;
  end loop;
end $slut501$;
