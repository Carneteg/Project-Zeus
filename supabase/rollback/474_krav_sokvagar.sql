drop function public.zeus_selftest_krav_sokvagar_474();
-- 436:s befintliga villkor, spärr och omplanering ligger kvar.
do $$
declare
  fn regprocedure := 'public.zeus_byggdel_obyggbar_regler_436(jsonb)'::regprocedure;
  src text := pg_get_functiondef(fn);
  ankare text := $a$         end
$a$;
  regel text := $b$         else (
           -- d. Klart-när kan sakna ett filnamn. Antaganden ger ingen skrivrätt.
           select 'obyggbar: ' || coalesce(upper(substring(rad from '(?i)\mK[1-9][0-9]*\M')), 'K'||n)
             || ' kräver en serverad fil bland delens sökvägar. ' || left(rad,160)
           from rader
           where rad ~* '(sidtext(en)?|sidans text|text(innehåll|en)? (på|i) (webb)?sidan|\m(webb|start|landnings)?sidan (visar|innehåller|anger)|på (webb|start)?sidan\M|\mhtml(-?text|en|fil(en)?)?\M|servera(d|de|s) (fil|sida)|textcontent|innertext)'
             and not exists (
               select from jsonb_array_elements_text(case when jsonb_typeof(p_del->'sokvagar')='array'
                 then p_del->'sokvagar' else '[]' end) v
               where v ~* '(^|/)(public|app|pages)(/|$)|(^|/)index\.[^/]+$|\.html?$|^\*\*?$')
           order by n limit 1)
         end
$b$;
begin
  if strpos(src,regel)=0 then raise exception '474 okänd källa'; end if;
  execute replace(src,regel,ankare);
end $$;
