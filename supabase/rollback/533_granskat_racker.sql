-- 533: vakten och de tre självtesterna är som före 533. Stoppar om en senare migration har ändrat någon av dem.
-- Kör i en transaktion. En andra körning ändrar ingenting.
create or replace function pg_temp.byt533(p_fn regprocedure, p_fore text, p_efter text, variadic p_par text[]) returns void
language plpgsql as $byt$
declare
  k text := pg_get_functiondef(p_fn);
begin
  if md5(k) = p_efter then
    return;  -- redan återställd
  end if;
  if md5(k) <> p_fore then
    raise exception '533: oväntad version av %', p_fn;
  end if;
  for i in 1..cardinality(p_par) by 2 loop
    if (length(k) - length(replace(k, p_par[i], ''))) <> length(p_par[i]) then
      raise exception '533: textbyte % finns inte exakt en gång i %', (i + 1) / 2, p_fn;
    end if;
    k := replace(k, p_par[i], p_par[i + 1]);
  end loop;
  execute k;
  if md5(pg_get_functiondef(p_fn)) <> p_efter then
    raise exception '533: fick inte den förväntade versionen av % (%)', p_fn, md5(pg_get_functiondef(p_fn));
  end if;
end $byt$;

select pg_temp.byt533('public.zeus_selftest_agarkort_grans_395()', '372f63f8be1385238689176f960fcb78', '7d0d952e09f0e9ace0b120ae367b0297',
$a$<> 'a2d0c057338c5f333e50a961fc311daf'$a$, $b$<> '1f1db9d73a988f23bcfc52ad0162c2f8'$b$,
$a$<> '75e109144e0b5a674369f752d426c3d9'$a$, $b$<> '5fe440bf857547469989e00c818277a8'$b$,
$a$<> 'e5daaab6261fddf5342b76ad6716a281'$a$, $b$<> '52b5b324fbbbd4e3e9359ce6e107a8ee'$b$);
revoke all on function public.zeus_selftest_agarkort_grans_395() from public, anon, authenticated, service_role;

select pg_temp.byt533('public.zeus_selftest_cockpit_fraga_320()', '1b20a51bc824f4d20579e91adc317f92', 'e4e6002ce3e3a61f06d779304e95769d',
$a$'f766d5de6f6984acbdcd848ae7e52f29', '52b5b324fbbbd4e3e9359ce6e107a8ee', 'e5daaab6261fddf5342b76ad6716a281')$a$, $b$'f766d5de6f6984acbdcd848ae7e52f29', '52b5b324fbbbd4e3e9359ce6e107a8ee')$b$,
$a$'e4371a03e8b22d8d3e8d3d49431efe32', '5fe440bf857547469989e00c818277a8', '75e109144e0b5a674369f752d426c3d9')$a$, $b$'e4371a03e8b22d8d3e8d3d49431efe32', '5fe440bf857547469989e00c818277a8')$b$);
revoke all on function public.zeus_selftest_cockpit_fraga_320() from public, anon, authenticated, service_role;

select pg_temp.byt533('public.zeus_selftest_mergevakt_cockpit_ja_316()', '4414ecfdc53b29cc56a029a082811f7e', '13193efab5f8a1e4aa9be08b2f7f4acd',
$a$'f766d5de6f6984acbdcd848ae7e52f29', '52b5b324fbbbd4e3e9359ce6e107a8ee', 'e5daaab6261fddf5342b76ad6716a281')$a$, $b$'f766d5de6f6984acbdcd848ae7e52f29', '52b5b324fbbbd4e3e9359ce6e107a8ee')$b$);
revoke all on function public.zeus_selftest_mergevakt_cockpit_ja_316() from public, anon, authenticated, service_role;

select pg_temp.byt533('public.zeus_merge_vakt()', '9822e5239e5ad9349afbfd144a8b4047', '031081d1048249bc8281183a5f91d141',
$a$    -- 533 (Tobias 2026-12-29, "Nej, granskat räcker"): fristående GODKÄNN på exakt den mergade headen och gröna prov räcker,
    -- även för filer i C-listan. Ett motsagt leveranskvitto blir ett ärende som förut.
    if not v_via and not v_motsagd and r.pr_nummer is not null
       and zeus_merge_granskad_533(r.auto_bevis, r.pr_nummer, r.sha) then
      insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)
      values ('merge', null, 'merge:pr:' || r.pr_nummer, r.auto_bevis->>'head_sha', r.sha,
              left('Granskad merge (533): PR #' || r.pr_nummer || ' mergades till main (' || left(r.sha, 7) || ') från head '
                   || left(r.auto_bevis->>'head_sha', 7) || ' med fristående GODKÄNN på exakt head ('
                   || (r.auto_bevis#>>'{granskning,url}') || ') och gröna prov. Ångras med en revert-PR.', 2000),
              r.auto_bevis || jsonb_build_object('merge_rapport', r.id))
      returning id into v_sjalv;
      update zeus_merge_rapport set kontrollerad_at = now(), via_verkstallare = false, fraga_id = null,
                                    sjalvandring_id = v_sjalv
       where id = r.id;
      n_prov := n_prov + 1;
      continue;
    end if;
    -- 395 (Tobias 2026-12-01, "Bygg hela lösningen nu"): en kritisk PR utan ägarkort$a$, $b$    -- 395 (Tobias 2026-12-01, "Bygg hela lösningen nu"): en kritisk PR utan ägarkort$b$);
revoke all on function public.zeus_merge_vakt() from public, anon, authenticated, service_role;

drop function if exists public.zeus_selftest_granskat_racker_533();
drop function if exists public.zeus_merge_granskad_533(jsonb, integer, text);
