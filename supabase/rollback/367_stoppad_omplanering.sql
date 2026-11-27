-- Återställning 367: en stoppad del planeras inte längre om av Zeus. De sju ersatta funktionerna får tillbaka sina
-- källor från före 367 ordagrant (textersättningarna baklänges, i omvänd ordning; ägare, ACL, säkerhet, volatilitet och
-- search_path oförändrade): zeus_selftest_projekt_lage_308, zeus_selftest_platstak_355, zeus_selftest_rokprov_343, zeus_projekt_puls,
-- zeus_projektens_lage, zeus_stopp_svep_339 och zeus_nasta_plan_hinder. De nya funktionerna zeus_stopp_*_367 och
-- självtestet tas bort. 367 lade inga tabeller, inställningar, triggrar eller cron-jobb.
-- Före allt: varje funktion som finns ska ha 367:s källa (eller redan källan från före 367), annars stoppar
-- återställningen innan något ändras. Körs med psql -1 (en transaktion). Idempotent: en andra körning ändrar ingenting.
-- Data: planeringsuppdrag som 367 har lagt står kvar (ett förslag går till ägaren som vanligt), liksom händelserna
-- stopp367_*. Öppna ärenden om stoppade delar (kalla stoppad_del) som 367 har satt till typen omplanering får tillbaka
-- typen de hade före 367 (hinder för ärenden som 367 öppnade), så att 339 hanterar dem som förut, och nästa åtgärd säger
-- att Zeus inte längre planerar om delen själv; fasen i underlaget (omplanering_367) står kvar som historik.
-- Inget annat ändras eller raderas.
-- Produktion endast via giltig ägarprövning och ordinarie driftflöde.
do $kalla367$
declare
  r record;
  v text;
begin
  for r in select * from (values
      ('public.zeus_nasta_plan_hinder(uuid)', 'fd2e44124654014171ddd6420d9bba91', '3d187ee74c1fbe2d0ff2c0ddff64fbd4'),
      ('public.zeus_stopp_svep_339()', '6f7bec62551176b420f297e705cddefd', 'a51329f2bcb1bb39077c0ccdb8eeb012'),
      ('public.zeus_projektens_lage()', '333cf82bb0f8f549c94e85c1e2d10f8e', 'd79a4ad3f8b41ad16434ff3592b1ce26'),
      ('public.zeus_projekt_puls()', '2ac8f704cbe721bd93d85a3a86bfd267', '99a20fba73a2c61ecebab83da24ca98e'),
      ('public.zeus_selftest_rokprov_343()', 'ce5da0b530cbc392f9ceb99823399b22', 'ed8133d894351b40f7158d5901c34c6f'),
      ('public.zeus_selftest_platstak_355()', 'c0a0a679ad7c2741b37df3f9d86e5741', '41f8b58657f591bfeaa51bc21a1c08d0'),
      ('public.zeus_selftest_projekt_lage_308()', '1c476493d13fa93263fcea33fed70c90', '13ded3d819fa3c46625731fa40478d79'),
      ('public.zeus_stopp_rensa_367(text,integer)', '243abf4f71606fba0ad9394d13a43dc3', '243abf4f71606fba0ad9394d13a43dc3'),
      ('public.zeus_stopp_omplanerbar_367(uuid)', 'b161b311cebcc16732526526e9cdfa31', 'b161b311cebcc16732526526e9cdfa31'),
      ('public.zeus_stopp_omplanera_ordrar_367(uuid)', 'a7c4c6531c19a0b4ebb28f1cd8721416', 'a7c4c6531c19a0b4ebb28f1cd8721416'),
      ('public.zeus_stopp_omplaneringsnot_367(uuid)', '4e6c76851871162d8cd8611e89b7e796', '4e6c76851871162d8cd8611e89b7e796'),
      ('public.zeus_stopp_arende_367(uuid,text,text,text,jsonb)', '308bb8fb4ee4bb2ac70787564672168f', '308bb8fb4ee4bb2ac70787564672168f'),
      ('public.zeus_stopp_omplanera_367(uuid)', '04c36de9a103a2848a99b4e88f56cfaf', '04c36de9a103a2848a99b4e88f56cfaf'),
      ('public.zeus_stopp_omplanera_svep_367()', '7835abdb01e025e3e2420db32baa9187', '7835abdb01e025e3e2420db32baa9187'),
      ('public.zeus_stopp_lage_367(uuid)', '865544d4b8758c167a1659719ccceb44', '865544d4b8758c167a1659719ccceb44'),
      ('public.zeus_selftest_stoppad_omplanering_367()', 'd85a8fb70f72fc9aae2172101abed88d', 'd85a8fb70f72fc9aae2172101abed88d')) x(fn, fore, efter) loop
    if to_regprocedure(r.fn) is null then
      if r.fn not like '%\_367(%' then
        raise exception 'återställning 367: % saknas. Ingenting ändrat.', r.fn;
      end if;
      continue;
    end if;
    v := md5(pg_get_functiondef(to_regprocedure(r.fn)));
    if v is distinct from r.fore and v is distinct from r.efter then
      raise exception 'återställning 367: % har en okänd källa (md5 %). Ingenting ändrat.', r.fn, v;
    end if;
  end loop;
end $kalla367$;

-- Ersättningarna baklänges, i omvänd ordning.
do $aterstall367$
declare
  r record;
  v_def text;
  v_md5 text;
  v_agare oid;
  v_acl text;
  v_sec boolean;
  v_vol "char";
  v_cfg text[];
  n int;
begin
  for r in select * from (values
    ('public.zeus_selftest_projekt_lage_308()', '1c476493d13fa93263fcea33fed70c90', '13ded3d819fa3c46625731fa40478d79',
     $g$    if (rad ->> 'lage') || '/' || (rad ->> 'vem') is distinct from 'blockerad/tobias'
       or coalesce(rad ->> 'nasta_steg', '') not like 'Ta ställning till den stoppade del 1%' then$g$,
     $n$    -- 367: en stoppad del som Zeus planerar om visas med 367:s läge (zeus_stopp_lage_367); annars som förut.
    if (zeus_stopp_lage_367(p[5]) is null
        and ((rad ->> 'lage') || '/' || (rad ->> 'vem') is distinct from 'blockerad/tobias'
             or coalesce(rad ->> 'nasta_steg', '') not like 'Ta ställning till den stoppade del 1%'))
       or (zeus_stopp_lage_367(p[5]) is not null
           and ((rad ->> 'lage') is distinct from (zeus_stopp_lage_367(p[5]) ->> 'lage')
                or (rad ->> 'vem') is distinct from (zeus_stopp_lage_367(p[5]) ->> 'vem')
                or (rad ->> 'nasta_steg') is distinct from (zeus_stopp_lage_367(p[5]) ->> 'nasta')
                or coalesce(rad ->> 'varfor', '') not like 'Del 1 är stoppad efter 1 försök%')) then$n$),
    ('public.zeus_selftest_platstak_355()', 'c0a0a679ad7c2741b37df3f9d86e5741', '41f8b58657f591bfeaa51bc21a1c08d0',
     $g$('public.zeus_selftest_rokprov_343()', 'ce5da0b530cbc392f9ceb99823399b22')$g$,
     $n$('public.zeus_selftest_rokprov_343()', 'ed8133d894351b40f7158d5901c34c6f')$n$),
    ('public.zeus_selftest_rokprov_343()', 'ce5da0b530cbc392f9ceb99823399b22', 'ed8133d894351b40f7158d5901c34c6f',
     $g$('zeus_nasta_plan_hinder(uuid)', 'fd2e44124654014171ddd6420d9bba91')$g$,
     $n$('zeus_nasta_plan_hinder(uuid)', '3d187ee74c1fbe2d0ff2c0ddff64fbd4')$n$),
    ('public.zeus_projekt_puls()', '2ac8f704cbe721bd93d85a3a86bfd267', '99a20fba73a2c61ecebab83da24ca98e',
     $g$      v_rubrik := case when v_delar = 0 then 'Ingen byggplan' else 'Del ' || v_del || ' har inte startat' end;
    end if;$g$,
     $n$      v_rubrik := case when v_delar = 0 then 'Ingen byggplan' else 'Del ' || v_del || ' har inte startat' end;
    end if;
    -- 367: en stoppad del som Zeus planerar om står inte "på tur" och saknar inte bara en byggorder. Rubriken och
    -- orsaken säger vad som händer (v_senaste lånas som mellanlager och sätts om direkt nedan).
    if v_lage in ('koar', 'star_still') and v_delar > 0 then
      v_senaste := zeus_stopp_lage_367(bp.id);
      if v_senaste is not null then
        v_rubrik := v_senaste ->> 'rubrik'; v_orsak := v_senaste ->> 'orsak';
        -- Zeus planerar om: projektet står inte still.
        if v_senaste ->> 'lage' = 'zeus_arbetar' then
          v_lage := 'arbetar'; v_rubrik := 'Zeus planerar om: ' || lower(left(v_rubrik, 1)) || substr(v_rubrik, 2);
        end if;
      end if;
    end if;$n$),
    ('public.zeus_projektens_lage()', '333cf82bb0f8f549c94e85c1e2d10f8e', 'd79a4ad3f8b41ad16434ff3592b1ce26',
     $g$        v_varfor := 'Zeus startar ingen ny del medan en del i planen är stoppad. '
                    || v_klara || ' av ' || v_delar || ' delar är klara.';$g$,
     $n$        v_varfor := 'Zeus startar ingen ny del medan en del i planen är stoppad. '
                    || v_klara || ' av ' || v_delar || ' delar är klara.';
        -- 367: en stoppad del som Zeus planerar om, eller vars nya plan väntar på ägaren, visas som det den är.
        h := zeus_stopp_lage_367(bp.id);
        if h is not null then
          v_lage := h ->> 'lage'; v_vem := h ->> 'vem'; v_nasta := h ->> 'nasta';
          v_varfor := (h ->> 'varfor') || ' ' || v_klara || ' av ' || v_delar || ' delar är klara.';
        end if;$n$),
    ('public.zeus_stopp_svep_339()', '6f7bec62551176b420f297e705cddefd', 'a51329f2bcb1bb39077c0ccdb8eeb012',
     $g$  foreach v_varv in array array[true, false] loop
    for r in$g$,
     $n$  foreach v_varv in array array[true, false] loop
    -- 367: efter varvet med Zeus egna försök och före varvet med frågorna planeras en stoppad del utan eget försök om.
    -- Delen har sedan ett ärende, så hanteringen nedan ställer ingen fråga om den (antingen omplanering eller fråga,
    -- aldrig båda). Ett fel här stoppar aldrig svepet.
    if not v_varv then
      begin
        perform zeus_stopp_omplanera_svep_367();
      exception when others then
        insert into agent_events (event_type, data)
        values ('stopp367_fel', jsonb_build_object('del', 'svep', 'kod', sqlstate, 'fel', left(sqlerrm, 300)));
      end;
    end if;
    for r in$n$),
    ('public.zeus_nasta_plan_hinder(uuid)', 'fd2e44124654014171ddd6420d9bba91', '3d187ee74c1fbe2d0ff2c0ddff64fbd4',
     $g$  if exists (select 1 from zeus_byggplaner b where b.project_id = p_projekt and b.status in ('forslag', 'godkand')) then
    return 'vantar: en plan väntar på ja eller byggs';$g$,
     $n$  -- 367: en godkänd plan som är låst av en stoppad del spärrar inte omplaneringen. Undantaget gäller bara i 367:s eget
  -- anrop (zeus.omplanering_367 är projektet, satt av zeus_stopp_omplanera_367 i dess transaktion); varje annan väg
  -- till planeringen ser spärren som förut.
  if exists (select 1 from zeus_byggplaner b where b.project_id = p_projekt and b.status in ('forslag', 'godkand'))
     and not (coalesce(current_setting('zeus.omplanering_367', true), '') = p_projekt::text
              and zeus_stopp_omplanera_ordrar_367(p_projekt) is not null) then
    return 'vantar: en plan väntar på ja eller byggs';$n$)
  ) x(sig, fore, efter, gammal, ny) loop
    v_def := pg_get_functiondef(to_regprocedure(r.sig));
    v_md5 := md5(v_def);
    if v_md5 = r.fore then
      continue;  -- redan källan från före 367
    end if;
    if v_md5 is distinct from r.efter then
      raise exception 'återställning 367: % har md5 %, väntad %. Ingenting ändrat.', r.sig, v_md5, r.efter;
    end if;
    n := (length(v_def) - length(replace(v_def, r.ny, ''))) / length(r.ny);
    if n <> 1 then
      raise exception 'återställning 367: 367:s text finns % gånger i %. Ingenting ändrat.', n, r.sig;
    end if;
    select p.proowner, coalesce(p.proacl::text, ''), p.prosecdef, p.provolatile, p.proconfig
      into v_agare, v_acl, v_sec, v_vol, v_cfg from pg_proc p where p.oid = to_regprocedure(r.sig);
    execute replace(v_def, r.ny, r.gammal);
    if md5(pg_get_functiondef(to_regprocedure(r.sig))) is distinct from r.fore then
      raise exception 'återställning 367: % fick inte väntad källa (md5 %)', r.sig, md5(pg_get_functiondef(to_regprocedure(r.sig)));
    end if;
    if exists (select 1 from pg_proc p where p.oid = to_regprocedure(r.sig)
                 and (p.proowner <> v_agare or coalesce(p.proacl::text, '') <> v_acl or p.prosecdef <> v_sec
                      or p.provolatile <> v_vol or p.proconfig is distinct from v_cfg)) then
      raise exception 'återställning 367: % ändrade ägare, rättigheter, säkerhet, volatilitet eller search_path', r.sig;
    end if;
  end loop;
end $aterstall367$;

-- Öppna ärenden som 367 har satt till typen omplanering: typen från före 367 igen, så att 339 hanterar dem som förut.
update public.zeus_arende a
   set underlag = (a.underlag - 'typ_fore_367') || jsonb_build_object('typ', coalesce(a.underlag ->> 'typ_fore_367', 'hinder')),
       nasta_atgard = 'Claude: föreslå en ny version av planen där delen delas upp eller tas bort (ägaren godkänner den), eller ta upp '
                      || 'delen med ägaren. Migration 367 är återställd: Zeus planerar inte om delen själv. Ett planeringsuppdrag '
                      || 'som redan är lagt går till ägaren som vanligt.',
       uppdaterad_at = now()
 where a.kalla = 'stoppad_del' and a.status in ('oppen', 'pagar') and a.underlag ->> 'typ' = 'omplanering';

drop function if exists public.zeus_selftest_stoppad_omplanering_367();
drop function if exists public.zeus_stopp_lage_367(uuid);
drop function if exists public.zeus_stopp_omplanera_svep_367();
drop function if exists public.zeus_stopp_omplanera_367(uuid);
drop function if exists public.zeus_stopp_arende_367(uuid, text, text, text, jsonb);
drop function if exists public.zeus_stopp_omplaneringsnot_367(uuid);
drop function if exists public.zeus_stopp_omplanera_ordrar_367(uuid);
drop function if exists public.zeus_stopp_omplanerbar_367(uuid);
drop function if exists public.zeus_stopp_rensa_367(text, integer);
