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
  if md5(src)<>'a180a68b32712769153ce5b3b7a268b0' or strpos(src,ankare)=0 then raise exception '474 okänd källa'; end if;
  execute replace(src,ankare,regel);
end $$;

create function public.zeus_selftest_krav_sokvagar_474()
returns table(test text,ok boolean,detalj text)
language plpgsql security definer set search_path=public,pg_temp as $$
declare
  pant jsonb:='{"nr":2,"sokvagar":["intakt.js"],"klart_nar":["K3 Sidans text visar insamlad pant i kronor"]}';
  prov boolean[];
begin
  begin
    update zeus_installningar set varde='true' where nyckel='byggbarhet.aktiv';
    prov:=array[
      zeus_byggdel_obyggbar_436(pant) like 'obyggbar: K3 %'
        and zeus_byggdel_obyggbar_436(pant||'{"sokvagar":["tests/**"],"klart_nar":["K3 Sidtexten visar pant"]}'::jsonb)
          like 'obyggbar: K3 %',
      zeus_byggdel_obyggbar_436(pant||'{"sokvagar":["intakt.js","prototyp/index.html"]}'::jsonb) is null,
      zeus_byggdel_obyggbar_436(pant||'{"klart_nar":["Beräkningen ger 25 kr för tio flaskor"]}'::jsonb) is null,
      zeus_byggdel_obyggbar_436(pant||'{"klart_nar":["En serverad fil visar priset"]}'::jsonb) like 'obyggbar: K1 %',
      not exists(select from unnest(array['public/**','index.tsx','app/page.tsx','pages/pant.js']) v
        where zeus_byggdel_obyggbar_436(pant||jsonb_build_object('sokvagar',jsonb_build_array(v))) is not null)];
    update zeus_installningar set varde='false' where nyckel='byggbarhet.aktiv';
    prov:=array_append(prov,zeus_byggdel_obyggbar_436(pant) is null);
    raise exception 'rollback 474';
  exception when raise_exception then if sqlerrm<>'rollback 474' then raise; end if; end;
  return query select namn,coalesce(prov[i],false),i||'/6'
    from unnest(array['Pant K3','prototyp','logik','serverad fil','serverade vägar','spärr av']) with ordinality u(namn,i);
end $$;
revoke all on function public.zeus_selftest_krav_sokvagar_474() from public,anon,authenticated,service_role;
