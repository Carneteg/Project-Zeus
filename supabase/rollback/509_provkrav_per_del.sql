-- Återställer zeus_order_provkrav_400 till läget efter 445. Kör i en transaktion, före återställning av 445.
-- Skriver inte över senare ändringar. Kan köras igen.
do $undo$
declare
  fn constant regprocedure := 'public.zeus_order_provkrav_400(uuid)'::regprocedure;
  def text := pg_get_functiondef(fn);
  r record;
begin
  if md5(def) = 'd23762ebea71f99146403caf8072792d' then
    for r in select * from (values
      (1, E'  v_webb jsonb;\nbegin\n', E'  v_webb jsonb;\n  v_del jsonb;\nbegin\n'),
      (2, E'  v_texter := zeus_provkrav_texter_400(o.project_id);\n',
          E'  v_del := zeus_provkrav_order_509(p_order);  -- 509: delens egna krav, hela planen vid sista delen\n'
          || E'  v_texter := array(select jsonb_array_elements_text(v_del -> ''passiva''));\n'),
      (3, E'  if v_alla ~* ''(formulär|',
          E'  v_alla := zeus_nya_krav_445(array(select jsonb_array_elements_text(v_del -> ''interaktiva'')));\n'
          || E'  if v_alla ~* ''(formulär|'),
      (4, E'  v_webb := zeus_webbprov_krav_400(o.klart_nar);\n',
          E'  if v_del -> ''sidor'' <> ''[]''::jsonb then\n'
          || E'    select coalesce(jsonb_agg(case when k ->> ''typ'' in (''formular'', ''betalning'', ''inloggning'')\n'
          || E'                                   then k || jsonb_build_object(''sidor'', v_del -> ''sidor'') else k end order by n), ''[]''::jsonb)\n'
          || E'      into v_krav from jsonb_array_elements(v_krav) with ordinality t(k, n);\n'
          || E'  end if;\n'
          || E'  v_webb := zeus_webbprov_krav_400(o.klart_nar);\n'),
      (5, E'  if jsonb_array_length(v_krav) = 0 and cardinality(v_texter) > 0 then\n',
          E'  if jsonb_array_length(v_krav) = 0 and cardinality(v_texter) > 0 and v_del ->> ''hela'' = ''true'' then\n'),
      (6, E'  return jsonb_build_object(''krav'', ''[{"typ": "sida"}]''::jsonb || v_krav,\n'
          || E'                            ''generiskt'', jsonb_array_length(v_krav) = 0,\n',
          E'  return jsonb_build_object(''krav'', jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(''typ'', ''sida'', ''sidor'',\n'
          || E'                              case when jsonb_array_length(v_krav) = 0 and cardinality(v_texter) > 0\n'
          || E'                                   then nullif(v_del -> ''filsidor'', ''[]''::jsonb) end))) || v_krav,\n'
          || E'                            ''generiskt'', jsonb_array_length(v_krav) = 0 and cardinality(v_texter) = 0,\n'))
      v(nr, fore, efter) order by nr desc loop
      def := replace(def, r.efter, r.fore);
    end loop;
    execute def;
  end if;
  if md5(pg_get_functiondef(fn)) <> 'e4684e975dcee2511af4a8e9027466c7' then
    raise exception '509 kan inte återställas, provkraven har ändrats';
  end if;
end $undo$;
drop function if exists public.zeus_selftest_provkrav_per_del_509();
drop function if exists public.zeus_provkrav_order_509(uuid);
drop function if exists public.zeus_provkrav_sidor_509(jsonb);
drop function if exists public.zeus_provkrav_urval_509(jsonb, integer, integer[]);
