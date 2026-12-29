-- 531: tillbaka till läget före 531. Provets tillstånd och kvittenser tas bort; supportärendena (417) står kvar. Stoppar om
-- en senare migration har ändrat zeus_roll_vack_415. Kör i en transaktion. En andra körning ändrar ingenting.
do $ater531$
declare
  fn constant regprocedure := 'public.zeus_roll_vack_415(uuid,text,text,text[],text,jsonb,text)'::regprocedure;
  k text;
begin
  if to_regclass('public.zeus_support_prov_531') is null then
    return;
  end if;
  k := pg_get_functiondef(fn);
  if md5(k) <> '6f15ff969d364340a944a7ef46c828d2' then
    raise exception '531: oväntad version av % (%)', fn, md5(k);
  end if;
  k := replace(k, ' and not zeus_support_prov_galler_531(p_project, p_roll, p_ref) then', ' then');
  k := replace(k, ' || zeus_support_prov_regel_531(p_project, p_roll, p_ref),', ',');
  execute k;
  if md5(pg_get_functiondef(fn)) <> 'aa368645acdfd453d4d2469a45b8f2b5' then
    raise exception '531: fick inte den tidigare versionen av %', fn;
  end if;
  drop function public.zeus_selftest_support_privat_prov_531();
  drop function public.zeus_support_prov_kvittera_531(uuid, text, uuid, text);
  drop function public.zeus_support_prov_lamna_531(uuid, text, uuid);
  drop function public.zeus_support_prov_svar_531(uuid, text, uuid);
  drop function public.zeus_support_prov_las_531(uuid, text);
  drop function public.zeus_support_prov_avsluta_531(uuid);
  drop function public.zeus_support_prov_skapa_531(uuid, text, int, int);
  drop function public.zeus_support_prov_regel_531(uuid, text, jsonb);
  drop function public.zeus_support_prov_galler_531(uuid, text, jsonb);
  drop table public.zeus_support_prov_arende_531;
  drop table public.zeus_support_prov_531;
end $ater531$;
