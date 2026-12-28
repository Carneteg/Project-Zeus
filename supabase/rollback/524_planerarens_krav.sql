-- 524: planerarens mål är som före 524. Stoppar om en senare migration har ändrat någon av de två funktionerna.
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

select pg_temp.byt524('public.zeus_projekt_byggstopp_425(uuid,boolean)', 'c6da67afbde80afcfaa1b23bfbd012ad', '424cf43be6dc0b8713cf505e6fd00607',
$b$  -- 524: kraven i ägarens förslag, om de får plats efter delarna.
  if length(v_bast) - length(v_kort) + length(v_krav) <= v_plats then
    v_journal := replace(v_journal, v_kort, v_krav);
    v_bast := replace(v_bast, v_kort, v_krav);
  end if;
  -- Äldre stopprader så länge$b$, $a$  -- Äldre stopprader så länge$a$,
$b$  -- 524: antalet krav som återstår har alltid plats i stycket. Kraven själva tar över raden nedan när de ryms.
  v_krav := public.zeus_forslag_kravstycke_524(p_projekt);
  if v_krav is not null then
    v_kort := E'\nKrav i ägarens godkända förslag som inte är byggda men inte ryms här (524): '
              || jsonb_array_length(public.zeus_forslag_kvarkrav_524(p_projekt)) || '.';
    v_journal := coalesce(v_journal, '') || v_kort;
  end if;
  v_bast := public.zeus_byggstopp_text_425(v_rader, 1, v_el, v_nr, 0, v_kvar, v_journal, false);
  if length(v_bast) > v_plats then
    v_text := public.zeus_byggstopp_text_425(v_rader, 0, v_el, v_nr, 0, v_kvar, null, true);
    if length(v_text) + length(v_krav) <= v_plats then
      v_text := v_text || v_krav;
    elsif length(v_text) + length(v_kort) <= v_plats then
      v_text := v_text || v_kort;
    end if;
$b$, $a$  v_bast := public.zeus_byggstopp_text_425(v_rader, 1, v_el, v_nr, 0, v_kvar, v_journal, false);
  if length(v_bast) > v_plats then
    v_text := public.zeus_byggstopp_text_425(v_rader, 0, v_el, v_nr, 0, v_kvar, null, true);
$a$,
$b$  v_data int;
  v_krav text;
  v_kort text;
begin$b$, $a$  v_data int;
begin$a$);
revoke all on function public.zeus_projekt_byggstopp_425(uuid, boolean) from public, anon, authenticated, service_role;

select pg_temp.byt524('public.zeus_produktforslag_planmal_433(uuid)', 'c82524b671d529ff88b1f80abae51cd2', '516f368f2d6c340ddf9475a2e440ff0e',
$b$    || coalesce(E'\n\nKrav som planen måste bära (433): skriv varje krav ordagrant som en rad i klart_nar för minst en del.\n'
         || (select string_agg('- ' || (k ->> 'text') || ' (mäts: ' || (k ->> 'matt') || ')', E'\n') from jsonb_array_elements(v_kvar) k),
         E'\n\nAlla krav i förslaget är redan byggda.')
    || coalesce(E'\nRedan byggda krav (524; planera dem inte igen, men behåll det som finns):\n'
         || (select string_agg('- ' || (k ->> 'text'), E'\n') from jsonb_array_elements(f.krav) k where not v_kvar @> jsonb_build_array(k)), '')
$b$, $a$    || E'\n\nKrav som planen måste bära (433): skriv varje krav ordagrant som en rad i klart_nar för minst en del.\n'
    || (select string_agg('- ' || (k ->> 'text') || ' (mäts: ' || (k ->> 'matt') || ')', E'\n') from jsonb_array_elements(f.krav) k)
$a$,
$b$    return null;
  end if;
  -- 524: bara när en gällande plan ersätts. Annars prövar 433 planen mot alla krav och sitt eget belopp, och då gäller de.
  v_kvar := f.krav;
  if zeus_gallande_plan_524(p_projekt) is not null then
    v_kvar := zeus_forslag_kvarkrav_524(p_projekt);
    ram := ram || jsonb_build_object('kvar_sek', zeus_forslag_ram_524(p_projekt));
  end if;
$b$, $a$    return null;
  end if;
$a$,
$b$  ram jsonb := zeus_produktforslag_planram_433(p_projekt);
  v_kvar jsonb;
begin$b$, $a$  ram jsonb := zeus_produktforslag_planram_433(p_projekt);
begin$a$);
revoke all on function public.zeus_produktforslag_planmal_433(uuid) from public, anon, authenticated, service_role;

drop function pg_temp.byt524(regprocedure, text, text, text[]);
drop function if exists public.zeus_selftest_planerarens_krav_524();
drop function if exists public.zeus_forslag_kravstycke_524(uuid);
drop function if exists public.zeus_forslag_ram_524(uuid);
drop function if exists public.zeus_forslag_kvarkrav_524(uuid);
drop function if exists public.zeus_gallande_plan_524(uuid);
