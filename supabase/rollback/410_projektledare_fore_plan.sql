-- Återställ 410. zeus_projektledare_steg_390 får tillbaka 390:s källa (md5 f95dea2942a7f9b7ee168f6be3cf2a8d),
-- zeus_fasgrind_status 357:s definition (md5 d27b57e2af15aea6b970d3b7c5633022), zeus_fasgrind_typ_check sina fem typer,
-- självtesterna 230, 253 (före 261), 262 och 388 sina källor (e3cc4b489342a51bc412ad43b7adb7db,
-- 74c69c71fada0d9d5f501d6f036fa642, 7223b57880556cbe851de2f12ffcee18, 87854081a2b0cb24c9881ba57562c62f), och 410:s
-- tabeller och funktioner tas bort. Exakta omvända textersättningar; varje källa ska vara 410:s eller redan den gamla,
-- annars ändras ingenting. Kan köras igen.
-- Bevaras som historik: hinder- och startraderna arkiveras i agent_events (projektledare_aterstallning_410), och 410:s
-- händelser står kvar. En rad i zeus_projektledare_arbete_390 som 410 startade före första planen står kvar; 390:s steg
-- ger den lage vantar_krav utan modellanrop tills en godkänd plan finns, eller så stoppas den med
-- zeus_projektledare_stopp_390.
do $ater410$
declare
  r record;
  src text;
  n int;
  g1 constant text := $g1$    select b.id into v_agarbeslut from public.zeus_agarbeslut b
     where b.project_id = p_projekt and b.status = 'vantar' and b.beslutsklass = 'affar'
       and (b.byggplan_id is null or exists (select 1 from public.zeus_byggplaner pl
         where pl.id = b.byggplan_id and pl.project_id = p_projekt and pl.status in ('forslag', 'godkand', 'klar')))
     order by b.skapad_at, b.id limit 1 for update nowait;$g1$;
  n1 constant text := $n1$    -- 410: bara ett kort som gäller allt (okand) eller som projektledaren redan väntar på stoppar hela steget.
    v_agarbeslut := public.zeus_projektledare_agargrind_410(p_projekt, p.id, a.agarbeslut_id);$n1$;
  g2 constant text := $g2$        v_order := public.zeus_byggorder_nasta(p_projekt);$g2$;
  n2 constant text := $n2$        -- 410: ett kort för just denna plan, pengar eller okand stoppar ordern, inte projektledaren.
        v_agarbeslut := public.zeus_projektledare_sparr_410(p_projekt, 'bygge', p.id);
        if v_agarbeslut is not null then
          a.lage := 'vantar_agare'; a.agarbeslut_id := v_agarbeslut; a.nasta_at := v_poll;
          a.orsak := 'byggorder_vantar_pa_agarbeslut_410';
          exit overgang;
        end if;
        v_order := public.zeus_byggorder_nasta(p_projekt);$n2$;
  g3 constant text := $g3$      a.orsak := 'godkand_plan_for_aktuella_krav_saknas';$g3$;
  n3 constant text := $n3$      a.orsak := case when p.id is null then public.zeus_projektledare_fore_plan_410(p_projekt)
                      else 'godkand_plan_for_aktuella_krav_saknas' end;$n3$;
  g4 constant text := $g4$      a.orsak := coalesce(v_slutbevis ->> 'orsak', 'projektets_slutverifiering_saknas');$g4$;
  n4 constant text := $n4$      a.orsak := coalesce(v_slutbevis ->> 'orsak', 'projektets_slutverifiering_saknas');
      perform public.zeus_projektledare_slutbevis_hinder_410(p_projekt, p.id, a.orsak, a.nasta_at,
        (v_slutbevis ->> 'arende_id')::uuid);$n4$;
  inlagg constant text := $i$-- 410: fasstegets mekanik; produktbeviset prövas i 410:s prov (delblocket rullas tillbaka).
update zeus_fasgrind set obligatorisk = false where id = 'f4100000-0000-4000-8000-000000000410';
$i$;
begin
  -- Kontroll först: ingenting ändras vid en okänd källa.
  for r in select * from (values
      ('public.zeus_projektledare_steg_390(uuid)', 'f95dea2942a7f9b7ee168f6be3cf2a8d', '6742daf2ff1ec8d81d44301cc8607157'),
      ('public.zeus_selftest_nasta_steg_230()', 'e3cc4b489342a51bc412ad43b7adb7db', '6916a43690b65a0d66ce1467744ccf00'),
      ('public.zeus_fore261_selftest_beslutsrouting_253()', '74c69c71fada0d9d5f501d6f036fa642', '9c141494b9275ced6dbf02b7735b746b'),
      ('public.zeus_selftest_beteende_262()', '7223b57880556cbe851de2f12ffcee18', '8530c7101e9bf544333827fc556799c8'),
      ('public.zeus_selftest_g0_388()', '87854081a2b0cb24c9881ba57562c62f', '36d34296c8769fe803cd4e980a457769')) x(fn, fore, efter) loop
    if md5(pg_get_functiondef(to_regprocedure(r.fn))) not in (r.fore, r.efter) then
      raise exception '410 återställning: okänd källa för %. Ingenting ändrat.', r.fn;
    end if;
  end loop;
  if md5(pg_get_viewdef('public.zeus_fasgrind_status'::regclass)) <> 'd27b57e2af15aea6b970d3b7c5633022'
     and position('zeus_produktbevis_410' in pg_get_viewdef('public.zeus_fasgrind_status'::regclass)) = 0 then
    raise exception '410 återställning: okänd definition av zeus_fasgrind_status. Ingenting ändrat.';
  end if;

  -- Arkivera hinder och startrader innan tabellerna tas bort.
  if to_regclass('public.zeus_projektledare_hinder_410') is not null then
    insert into public.agent_events(event_type, data)
    select 'projektledare_aterstallning_410', jsonb_build_object('hinder', to_jsonb(h)) from public.zeus_projektledare_hinder_410 h;
  end if;
  if to_regclass('public.zeus_projektledare_start_410') is not null then
    insert into public.agent_events(event_type, data)
    select 'projektledare_aterstallning_410', jsonb_build_object('start', to_jsonb(s)) from public.zeus_projektledare_start_410 s;
  end if;

  -- 390:s steg.
  src := pg_get_functiondef('public.zeus_projektledare_steg_390(uuid)'::regprocedure);
  if md5(src) = '6742daf2ff1ec8d81d44301cc8607157' then
    execute replace(replace(replace(replace(src, n1, g1), n2, g2), n3, g3), n4, g4);
  end if;
  -- Självtesterna 230, 253 och 262: ta bort 410:s två rader (med indrag) före ankaret.
  for r in select * from (values
      ('public.zeus_selftest_nasta_steg_230()', '6916a43690b65a0d66ce1467744ccf00', '        '),
      ('public.zeus_fore261_selftest_beslutsrouting_253()', '9c141494b9275ced6dbf02b7735b746b', '      '),
      ('public.zeus_selftest_beteende_262()', '8530c7101e9bf544333827fc556799c8', '      ')) x(fn, efter, indrag) loop
    src := pg_get_functiondef(to_regprocedure(r.fn));
    if md5(src) = r.efter then
      execute replace(src, r.indrag || replace(inlagg, E'\n', E'\n' || r.indrag), r.indrag);
    end if;
  end loop;
  src := pg_get_functiondef('public.zeus_selftest_g0_388()'::regprocedure);
  if md5(src) = '36d34296c8769fe803cd4e980a457769' then
    execute replace(replace(src, '2cf30613ede1167f1e4c999eac405122', '941d49cacae9f1c89c01ddeda4b28f6a'),
                    '4519614a2573d0013ade1e62d7651a22', '7e4298251107c0658dfd6fd57416df7d');
  end if;

  -- Fasgrinden: 357:s vy, kravet och typkontrollen.
  -- 357:s egen text (supabase/migrations/357_fasgrind_agaren_avgor.sql), så att definitionen blir exakt 357:s.
  execute $vy$create or replace view public.zeus_fasgrind_status with (security_invoker = true) as
with p as (
  select bp.id, bp.status, bp.phase, zeus_fas_steg(bp.phase) as steg
    from board_projects bp where bp.status <> 'dödad'
),
kill as (
  select x.project_id, array_agg(x.orsak order by x.orsak) as utlosta from (
    select m.project_id, 'Milstolpe ' || m.titel || ': ' || m.kill_orsak as orsak
      from zeus_milstolpar_status m where m.kill_utlost
    union all
    select s.project_id, case k when 'ingen_intakt' then 'Stoppkriterium: ingen verifierad intäkt'
                                when 'lag_intakt' then 'Stoppkriterium: låg intäkt'
                                else 'Stoppkriterium: ' || k end
      from zeus_projekt_status s cross join lateral unnest(s.stoppkriterier) as k
     where k <> 'ingen_efterfragan'  -- 357
  ) x group by x.project_id
),
fakta as (
  select p.id as project_id,
         coalesce(ps.intakt_verifierad_sek, 0) as intakt,
         pl.version as plan_version, pl.delar as plan_delar, pl.godkanda as plan_godkanda,
         pm.mal, pm.varde, coalesce(pm.verifierad, false) as mal_verifierad,
         kill.utlosta
    from p
    left join zeus_projekt_status ps on ps.project_id = p.id
    left join lateral (
      select b.version, jsonb_array_length(b.delar) as delar,
             (select count(*) from jsonb_array_elements(b.delar) d
               where exists (select 1 from zeus_byggorder o
                              where o.plan_id = b.id and o.del_nr = (d ->> 'nr')::int and o.status = 'godkand')) as godkanda
        from zeus_byggplaner b where b.id = zeus_byggplan_gallande(p.id)  -- 230: godkänd, annars senast klar
    ) pl on true
    left join zeus_projekt_mal pm on pm.project_id = p.id
    left join kill on kill.project_id = p.id
),
krav as (
  select p.id as project_id, s.n as till_steg, g.id as krav_id, g.typ, g.rubrik, g.obligatorisk,
         null::text as m_status, null::text as bevis_text, null::text as bevis_kalla, null::timestamptz as uppfylld_at
    from p cross join generate_series(1, 5) as s(n)
    join zeus_fasgrind g on g.project_id is null and coalesce(g.till_steg, s.n) = s.n
  union all
  select g.project_id, g.till_steg, g.id, g.typ, g.rubrik, g.obligatorisk, null, g.bevis_text, g.bevis_kalla, g.uppfylld_at
    from zeus_fasgrind g join p on p.id = g.project_id
  union all
  select m.project_id, m.till_steg, m.id, 'milstolpe_nadd', 'Milstolpe nådd: ' || m.titel, true, m.status,
         m.bevis_text, m.bevis_kalla, m.markerad_at
    from zeus_milstolpar m join zeus_initiativ i on i.id = m.initiativ_id join p on p.id = m.project_id
   where m.till_steg is not null and m.status <> 'stoppad' and i.status <> 'stoppat'
),
utfall as (
  select k.*, f.intakt, f.plan_version, f.plan_delar, f.plan_godkanda, f.mal, f.varde, f.mal_verifierad, f.utlosta,
         case k.typ
           when 'byggplan_klar' then coalesce(f.plan_delar > 0 and f.plan_godkanda = f.plan_delar, false)
           when 'intakt_verifierad' then f.intakt > 0
           when 'mal_natt' then coalesce(f.mal_verifierad and f.varde >= f.mal, false)
           when 'inga_kill' then f.utlosta is null
           when 'manuellt' then k.uppfylld_at is not null
           when 'milstolpe_nadd' then k.m_status = 'nadd'
           else false end as ok
    from krav k join fakta f on f.project_id = k.project_id
)
select u.project_id, p.steg, u.till_steg, coalesce(u.till_steg = p.steg + 1, false) as nasta,
       u.krav_id, u.typ, u.rubrik, u.obligatorisk, u.ok as uppfylld,
       case u.typ
         when 'byggplan_klar' then coalesce('Plan v' || u.plan_version || ': ' || u.plan_godkanda || ' av ' || u.plan_delar || ' delar godkända',
                                            'Ingen godkänd byggplan')
         when 'intakt_verifierad' then 'Verifierad intäkt ' || round(u.intakt, 2) || ' kr'
         when 'mal_natt' then case when u.mal is null then 'Inget mätbart mål satt'
                                   when not u.mal_verifierad then 'Målet ' || u.mal || ' saknar verifierad källa'
                                   else 'Värde ' || coalesce(u.varde::text, 'okänt') || ' av målet ' || u.mal end
         when 'inga_kill' then coalesce(array_to_string(u.utlosta, ' · '), 'Inga utlösta')
         when 'manuellt' then coalesce(u.bevis_text, case when u.ok then 'Bevis inlagt' else 'Bevis saknas' end)
         when 'milstolpe_nadd' then case u.m_status when 'nadd' then coalesce(u.bevis_text, 'Nådd')
                                                    when 'utlost' then 'Kill-kriteriet är utlöst'
                                                    else 'Inte nådd än' end
       end as bevis,
       case u.typ
         when 'byggplan_klar' then 'zeus_byggorder'
         when 'intakt_verifierad' then 'board_revenue'
         when 'mal_natt' then 'zeus_projekt_mal'
         when 'inga_kill' then 'zeus_milstolpar, zeus_projekt_status'
         else u.bevis_kalla end as kalla,
       case when u.ok then u.uppfylld_at end as uppfylld_at
  from utfall u join p on p.id = u.project_id;$vy$;
  delete from public.zeus_fasgrind where id = 'f4100000-0000-4000-8000-000000000410';
  if exists (select 1 from public.zeus_fasgrind where typ = 'produktbevis') then
    raise exception '410 återställning: ett annat krav av typen produktbevis finns; ingenting ändrat';
  end if;
  alter table public.zeus_fasgrind drop constraint if exists zeus_fasgrind_typ_check;
  alter table public.zeus_fasgrind add constraint zeus_fasgrind_typ_check
    check (typ = any (array['byggplan_klar', 'intakt_verifierad', 'mal_natt', 'inga_kill', 'manuellt']));

  -- 410:s egna funktioner och tabeller.
  drop function if exists public.zeus_selftest_projektledare_fore_plan_410();
  drop function if exists public.zeus_projektledare_start_410(uuid);
  drop function if exists public.zeus_projektledare_slutbevis_hinder_410(uuid, uuid, text, timestamptz, uuid);
  drop function if exists public.zeus_projektledare_fore_plan_410(uuid);
  drop function if exists public.zeus_projektledare_agargrind_410(uuid, uuid, uuid);
  drop function if exists public.zeus_projektledare_far_410(uuid, text, uuid);
  drop function if exists public.zeus_projektledare_sparr_410(uuid, text, uuid);
  drop function if exists public.zeus_agarkort_stoppar_410(text, uuid, text, uuid);
  drop function if exists public.zeus_agarkort_atgardsklass_410(text, text, uuid);
  drop function if exists public.zeus_projektledare_hinder_satt_410(uuid, text, text, text, text, timestamptz, text, text, jsonb);
  drop function if exists public.zeus_projektledare_hinder_stang_410(uuid);
  drop function if exists public.zeus_projektledare_kriterium_410(uuid, text, jsonb);
  drop function if exists public.zeus_produktbevis_410(uuid);
  drop table if exists public.zeus_projektledare_hinder_410;
  drop table if exists public.zeus_projektledare_start_410;

  -- Efterkontroll.
  for r in select * from (values
      ('public.zeus_projektledare_steg_390(uuid)', 'f95dea2942a7f9b7ee168f6be3cf2a8d'),
      ('public.zeus_selftest_nasta_steg_230()', 'e3cc4b489342a51bc412ad43b7adb7db'),
      ('public.zeus_fore261_selftest_beslutsrouting_253()', '74c69c71fada0d9d5f501d6f036fa642'),
      ('public.zeus_selftest_beteende_262()', '7223b57880556cbe851de2f12ffcee18'),
      ('public.zeus_selftest_g0_388()', '87854081a2b0cb24c9881ba57562c62f')) x(fn, fore) loop
    if md5(pg_get_functiondef(to_regprocedure(r.fn))) <> r.fore then
      raise exception '410 återställning: % fick inte tillbaka sin källa (md5 %)', r.fn, md5(pg_get_functiondef(to_regprocedure(r.fn)));
    end if;
  end loop;
  if md5(pg_get_viewdef('public.zeus_fasgrind_status'::regclass)) <> 'd27b57e2af15aea6b970d3b7c5633022' then
    raise exception '410 återställning: zeus_fasgrind_status fick inte tillbaka 357:s definition';
  end if;
end $ater410$;
