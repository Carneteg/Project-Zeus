-- 524: en plan som ersätter en godkänd plan går till ägaren igen, 426 räknar bara sina egna godkännanden och målen är som före 524.
-- Planer som redan har godkänts och loggen står kvar. Stoppar om en senare migration har ändrat någon av de fyra funktionerna.
-- Kör i en transaktion. En andra körning ändrar ingenting.
create function pg_temp.byt524(p_fn regprocedure, p_fore text, p_efter text, variadic p_par text[]) returns void
language plpgsql as $byt$
declare
  k text := pg_get_functiondef(p_fn);
begin
  if md5(k) = p_efter then
    return;  -- redan återställd
  end if;
  if md5(k) <> p_fore then
    raise exception '524: oväntad version av %', p_fn;
  end if;
  for i in 1..cardinality(p_par) by 2 loop
    if (length(k) - length(replace(k, p_par[i], ''))) <> length(p_par[i]) then
      raise exception '524: textbyte % finns inte exakt en gång i %', (i + 1) / 2, p_fn;
    end if;
    k := replace(k, p_par[i], p_par[i + 1]);
  end loop;
  execute k;
  if md5(pg_get_functiondef(p_fn)) <> p_efter then
    raise exception '524: fick inte den förväntade versionen av % (%)', p_fn, md5(pg_get_functiondef(p_fn));
  end if;
end $byt$;

select pg_temp.byt524('public.zeus_projekt_byggstopp_425(uuid,boolean)', '22893e26e779c623d47a7e99d22c323b', '424cf43be6dc0b8713cf505e6fd00607',
$b$  -- 524: kraven i ägarens förslag. De går före delarnas data bara när alla delar ändå inte får plats; då går planen till
  -- ägaren om den bara prövas av 426, men 433 kan godkänna den på kraven.
  if length(v_bast) + length(v_krav) <= v_plats then
    v_journal := coalesce(v_journal, '') || v_krav;
    v_bast := v_bast || v_krav;
  elsif d < cardinality(v_el) then
    v_fore := v_bast;
    v_d := d;
    while d > 0 and length(v_bast) + length(v_krav) > v_plats loop
      d := d - 1;
      v_bast := public.zeus_byggstopp_text_425(v_rader, 1, v_el, v_nr, d, v_kvar, v_journal, false);
    end loop;
    if length(v_bast) + length(v_krav) <= v_plats then
      v_journal := coalesce(v_journal, '') || v_krav;
      v_bast := v_bast || v_krav;
    else  -- kraven får inte plats ens utan delarna; behåll delarna
      v_bast := v_fore;
      d := v_d;
    end if;
  end if;
  -- Äldre stopprader så länge$b$, $a$  -- Äldre stopprader så länge$a$,
$b$  v_bast := public.zeus_byggstopp_text_425(v_rader, 1, v_el, v_nr, 0, v_kvar, v_journal, false);
  v_krav := public.zeus_forslag_kravstycke_524(p_projekt);
  if length(v_bast) > v_plats then
    v_text := public.zeus_byggstopp_text_425(v_rader, 0, v_el, v_nr, 0, v_kvar, null, true);
    if length(v_text) + length(v_krav) <= v_plats then
      v_text := v_text || v_krav;
    end if;
$b$, $a$  v_bast := public.zeus_byggstopp_text_425(v_rader, 1, v_el, v_nr, 0, v_kvar, v_journal, false);
  if length(v_bast) > v_plats then
    v_text := public.zeus_byggstopp_text_425(v_rader, 0, v_el, v_nr, 0, v_kvar, null, true);
$a$,
$b$  v_data int;
  v_krav text;
  v_fore text;
  v_d int;
begin$b$, $a$  v_data int;
begin$a$);
revoke all on function public.zeus_projekt_byggstopp_425(uuid, boolean) from public, anon, authenticated, service_role;

select pg_temp.byt524('public.zeus_produktforslag_planmal_433(uuid)', '735290ba10fe85a34cc89c44bd1621d0', '516f368f2d6c340ddf9475a2e440ff0e',
$b$    || coalesce(E'\n\nKrav som planen måste bära (433): skriv varje krav ordagrant som en rad i klart_nar för minst en del.\n'
         || (select string_agg('- ' || (k ->> 'text') || ' (mäts: ' || (k ->> 'matt') || ')', E'\n') from jsonb_array_elements(v_kvar) k),
         E'\n\nAlla krav i förslaget är redan byggda.')
    || coalesce(E'\nRedan byggda krav (524; planera dem inte igen, men behåll det som finns):\n'
         || (select string_agg('- ' || (k ->> 'text'), E'\n') from jsonb_array_elements(f.krav) k where not v_kvar @> jsonb_build_array(k)), '')
$b$, $a$    || E'\n\nKrav som planen måste bära (433): skriv varje krav ordagrant som en rad i klart_nar för minst en del.\n'
    || (select string_agg('- ' || (k ->> 'text') || ' (mäts: ' || (k ->> 'matt') || ')', E'\n') from jsonb_array_elements(f.krav) k)
$a$,
$b$  ram jsonb := zeus_produktforslag_planram_433(p_projekt) || jsonb_build_object('kvar_sek', zeus_forslag_ram_524(p_projekt));
  v_kvar jsonb := zeus_forslag_kvarkrav_524(p_projekt);
begin$b$, $a$  ram jsonb := zeus_produktforslag_planram_433(p_projekt);
begin$a$);
revoke all on function public.zeus_produktforslag_planmal_433(uuid) from public, anon, authenticated, service_role;

select pg_temp.byt524('public.zeus_teknisk_plan_jamfor_426(uuid)', '71a6cc56ea1aea8496f9ea27f4a8a16e', '564b66db13f7a658f4f366706ecac1a2',
$b$'Zeus har redan godkänt två planer i rad$b$, $a$'Zeus har redan godkänt två omplaneringar i rad$a$,
$b$  v_kedja := zeus_ja_i_rad_524(pl.project_id, v_t0);
$b$, $a$  select count(*) into v_kedja from agent_events y
   where y.event_type = 'plan_teknisk_omplanering_426' and y.data ->> 'utfall' = 'godkand'
     and y.data ->> 'project_id' = pl.project_id::text and y.created_at > coalesce(v_t0, '-infinity'::timestamptz);
$a$,
$b$ not like 'zeus_teknisk_omplanering_426%'
     and coalesce(y.svar_av, '') not like 'produktforslag_433%';
  select greatest(v_t0, max(f.besvarad_at)) into v_t0 from zeus_produktforslag f where f.project_id = pl.project_id and f.status = 'godkand';
$b$, $a$ not like 'zeus_teknisk_omplanering_426%';
$a$,
$b$  -- k. kedjetak: högst två godkännanden i rad av 426 eller 433 utan ett annat ja på en plan eller ett förslag (524)
$b$, $a$  -- k. kedjetak: högst två godkännanden av 426 i rad utan ett annat ja på en plan i projektet
$a$,
$b$  v_text_ny := zeus_texter_524(pl.delar, false);  -- 524: "\nBetalning" i JSON-text är inte ordet betalning
  v_text_gammal := zeus_texter_524(g.delar, false);
$b$, $a$  v_text_ny := lower(pl.delar::text);
  v_text_gammal := lower(g.delar::text);
$a$);
revoke all on function public.zeus_teknisk_plan_jamfor_426(uuid) from public, anon, authenticated, service_role;

select pg_temp.byt524('public.zeus_produktforslag_plan_jamfor_433(uuid)', '5b0a90baa88c6681e50997ebeb245120', '6202ad1019f0c600f94763501f746371',
$b$unnest(zeus_teknisk_plan_kanaler_426(v_ptext) || zeus_agarord_524(v_ptext))
               except select unnest(zeus_teknisk_plan_kanaler_426(v_ftext) || zeus_agarord_524(v_ftext)))$b$, $a$unnest(zeus_teknisk_plan_kanaler_426(lower(pl.delar::text)))
               except select unnest(zeus_teknisk_plan_kanaler_426(v_ftext)))$a$,
$b$zeus_teknisk_plan_vardar_426(v_ptext)$b$, $a$zeus_teknisk_plan_vardar_426(lower(pl.delar::text))$a$,
$b$  -- Inga nya värdar eller kanalord jämfört med förslaget och de planer ägaren själv har sagt ja till (426:s ordlistor).
  -- 524: det som förslaget säger nej till räknas inte som känt. Kraven prövas inte mot sig själva ("fungerar utan inloggning").
  v_ftext := zeus_texter_524(jsonb_build_array(f.vad, f.for_vem, f.funktioner, f.krav, f.ytor,
                             (select jsonb_agg(y.delar) from zeus_byggplaner y join zeus_agarbeslut z on z.byggplan_id = y.id
                               where y.project_id = pl.project_id and z.svar = 'ja' and (z.svar_av like '%@%' or z.svar_av = 'agaren')
                                 and z.besvarad_at > f.besvarad_at)), true);
  v_ptext := zeus_texter_524(pl.delar, false);
  for i in 0..jsonb_array_length(f.krav) - 1 loop
    v_ptext := replace(v_ptext, lower(btrim(f.krav -> i ->> 'text')), ' ');
  end loop;
$b$, $a$  -- Inga nya värdar eller kanalord jämfört med förslagets text (426:s ordlistor)
  v_ftext := lower(concat_ws(' ', f.vad, f.for_vem, f.funktioner::text, f.ingar_inte::text, f.krav::text, f.ytor::text,
                             f.team::text, f.agarens_kommentar));
$a$,
$b$  -- 524: den ersatta planen räknas bara med det som är byggt (500), och bara de krav som återstår prövas.
  v_ram := zeus_forslag_ram_524(pl.project_id);
  v_krav := zeus_forslag_kvarkrav_524(pl.project_id);
  v_info := v_info || jsonb_build_object('ram_kvar_sek', v_ram, 'krav_kvar', jsonb_array_length(v_krav));
  if jsonb_array_length(v_krav) = 0 then
    return v_info || jsonb_build_object('hinder', 'förslagets krav är redan byggda; mer än så avgör ägaren');
  end if;
  v_hinder := zeus_produktforslag_plan_folj_433(v_krav, pl.delar, pl.total_sek, v_ram);
$b$, $a$  v_info := v_info || jsonb_build_object('ram_kvar_sek', ram -> 'kvar_sek');
  v_hinder := zeus_produktforslag_plan_folj_433(f.krav, pl.delar, pl.total_sek, (ram ->> 'kvar_sek')::numeric);
$a$,
$b$and y.skapad_at > v_ja.ja_at) then
    return v_info || jsonb_build_object('hinder', 'ägaren har styrt om projektet sedan sitt senaste ja');$b$, $a$and y.skapad_at > f.besvarad_at) then
    return v_info || jsonb_build_object('hinder', 'ägaren har styrt om projektet sedan förslaget godkändes');$a$,
$b$and y.svar = 'nej' and y.besvarad_at > v_ja.ja_at) then
    return v_info || jsonb_build_object('hinder', 'ägaren har sagt nej till en plan sedan sitt senaste ja');$b$, $a$and y.svar = 'nej' and y.besvarad_at > f.besvarad_at) then
    return v_info || jsonb_build_object('hinder', 'ägaren har sagt nej till en plan sedan förslaget godkändes');$a$,
$b$and y.beslutad_at > v_ja.ja_at)
     or exists$b$, $a$and y.beslutad_at > f.besvarad_at)
     or exists$a$,
$b$  -- Ägarens ord sedan hens senaste egna ja (524), och högst två planer i rad utan ett sådant ja
  select * into v_ja from zeus_agarens_ja_524(pl.project_id);
  if t.created_at < v_ja.ja_at then
    return v_info || jsonb_build_object('hinder', 'planeringen började före ägarens senaste ja');
  end if;
  if v_ja.kommentar is not null then
    return v_info || jsonb_build_object('hinder', 'ägarens senaste ja hade en kommentar');
  end if;
  if exists (select 1 from zeus_malprofil m where m.project_id = pl.project_id and m.status = 'gallande' and m.skapad_at > v_ja.ja_at) then
    return v_info || jsonb_build_object('hinder', 'projektets mål har ändrats sedan ägarens senaste ja');
  end if;
  -- Ett ja med kommentar på en annan fråga kan vara en ny riktning som planeraren aldrig fick se.
  if exists (select 1 from zeus_agarbeslut y where y.project_id = pl.project_id and y.besvarad_at > v_ja.ja_at
               and (y.svar = 'nej' or (y.svar = 'ja' and btrim(y.kommentar) <> '')))
     or exists (select 1 from zeus_produktforslag y where y.project_id = pl.project_id and y.agarens_svar <> 'godkann'
                  and y.besvarad_at > v_ja.ja_at) then
    return v_info || jsonb_build_object('hinder', 'ägaren har sagt nej eller skrivit en kommentar i projektet sedan sitt senaste ja');
  end if;
  if zeus_ja_i_rad_524(pl.project_id, v_ja.ja_at) >= 2 then
    return v_info || jsonb_build_object('hinder', 'Zeus har redan godkänt två planer i rad i projektet; nästa går till ägaren');
  end if;
$b$, $a$  -- Ägarens ord sedan förslaget godkändes
$a$,
$b$  -- 524 (Tobias 2026-12-28 "Bara planer med alla krav"): planen får ersätta en godkänd plan, men inte en spärrad och inte
  -- en som stoppades av pengar, tak eller en skyddsregel (426:s ägargrind, här också för uppdrag i felkön).
  if exists (select 1 from zeus_byggplaner y where y.project_id = pl.project_id and y.id <> pl.id and y.status = 'sparrad') then
    return v_info || jsonb_build_object('hinder', 'planen ersätter en spärrad plan');
  end if;
  select * into g from zeus_byggplaner y where y.project_id = pl.project_id and y.id <> pl.id and y.status = 'godkand';
  if g.id is not null and exists (select 1 from zeus_byggorder o where o.project_id = pl.project_id
                                    and (o.status in ('byggs', 'granskas') or exists (select 1 from zeus_moln_korningar k
                                           where k.byggorder_id = o.id and k.status in ('begard', 'startad')))) then
    return v_info || jsonb_build_object('hinder', 'en del byggs just nu; planen skulle avbryta den');
  end if;
  if g.id is not null then
    v_info := v_info || jsonb_build_object('ersatt_plan', g.id, 'ersatt_version', g.version);
    if exists (select 1 from zeus_byggorder o left join agent_tasks x on x.id = o.task_id
                where o.plan_id = g.id and (o.status = 'stoppad' or (o.status = 'planerad' and x.status = 'failed' and x.i_felko))
                  and not exists (select 1 from agent_events z where z.event_type = 'byggorder_tekniskt_stopp_424'
                                    and z.data ->> 'order' = o.id::text)
                  and (zeus_felsignatur(o.utfall) in ('kostnadstak', 'tidstak', 'stegtak', 'budget', 'skyddsregel', 'forbedomning')
                       or zeus_felsignatur(x.error) in ('kostnadstak', 'tidstak', 'stegtak', 'budget', 'skyddsregel', 'forbedomning')
                       or concat_ws(' ', o.utfall, x.error, x.felko_orsak)
                          ~* '(skyddsregeln|governance_escalation|\[GOVERNANCE_FLAG\]|stoppad vid kostnadstak|budget_sp|budget tog slut)')) then
      return v_info || jsonb_build_object('hinder', 'den gällande planen stoppades av pengar, ett tak eller en skyddsregel');
    end if;
  end if;
$b$, $a$  -- En omplanering (planen ersätter en godkänd eller spärrad plan) prövas av 426 eller ägaren, aldrig av 433:
  -- annars går 433 förbi 426:s kedjetak och dess ägargrind för stopp som inte är tekniska.
  if exists (select 1 from zeus_byggplaner y where y.project_id = pl.project_id and y.id <> pl.id
               and y.status in ('godkand', 'sparrad')) then
    return v_info || jsonb_build_object('hinder', 'planen ersätter en godkänd plan; omplaneringen prövas av 426 eller ägaren');
  end if;
$a$,
$b$  v_nya text[];
  g zeus_byggplaner;
  v_ja record;
  v_krav jsonb;
  v_ram numeric;
  v_ptext text;
begin$b$, $a$  v_nya text[];
begin$a$);
revoke all on function public.zeus_produktforslag_plan_jamfor_433(uuid) from public, anon, authenticated, service_role;

drop function pg_temp.byt524(regprocedure, text, text, text[]);
drop function if exists public.zeus_selftest_plan_ersatter_plan_524();
drop function if exists public.zeus_forslag_kravstycke_524(uuid);
drop function if exists public.zeus_agarord_524(text);
drop function if exists public.zeus_texter_524(jsonb, boolean);
drop function if exists public.zeus_forslag_ram_524(uuid);
drop function if exists public.zeus_ja_i_rad_524(uuid, timestamptz);
drop function if exists public.zeus_agarens_ja_524(uuid);
drop function if exists public.zeus_forslag_kvarkrav_524(uuid);
