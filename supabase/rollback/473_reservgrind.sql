drop function public.zeus_selftest_reservgrind_473();
drop function public.zeus_modellanslutning_kandidat(uuid,text,text,text,uuid,boolean);

-- G1:s omförsöksprov behöver en konkret tillfällig hopporsak.
do $$
declare r record; src text;
begin
  for r in select * from (values
    ('public.zeus_utredning_felko(uuid,boolean)', '978de62d7133f761283ede8ae6c8ce58',
     $a$zeus_felklass_472(x.error) in ('verifiering','max_tokens','styrflagga','ingen_modell')$a$, $b$zeus_felklass_472(x.error) in ('verifiering','max_tokens','styrflagga')$b$),
    ('public.zeus_tillfalligt_fel(text)', 'd8044faaa28d28c14e5ce0114ec09344',
     $a$if zeus_felklass_472(p_fel)='ingen_modell' then
    return p_fel ~* '\m[1-9][0-9]*x (kvot|anslutning)\M';
  end if;
  return p_fel ~*$a$, $b$return zeus_felklass_472(p_fel)='ingen_modell' or p_fel ~*$b$),
    ('public.zeus_selftest_grundstabilitet_472()', 'e6b177f2afd243447717591ad19e8230',
     $a$växeln HTTP 409 ingen_modell: 1x kvot'$a$, $b$växeln HTTP 409 ingen_modell'$b$)
  ) v(fn, kall_md5, gammal, ny) loop
    src:=pg_get_functiondef(r.fn::regprocedure);
    if md5(src) is distinct from r.kall_md5 or strpos(src,r.gammal)=0 then
      raise exception '473 okänd källa %',r.fn;
    end if;
    execute replace(src,r.gammal,r.ny);
  end loop;
end $$;
