-- Återställning av 437 (flödesprov): återställer 400:s tre funktioner till källan före 437 (tar bort exakt de
-- insatta raderna), tar bort 437:s funktioner och inställningen flodesprov.aktiv. Ingen data ändrades av 437.
do $rollback437$
declare
  r record;
  v_def text;
begin
  for r in select * from (values
      ('public.zeus_order_provkrav_400(uuid)',
       E'  v_krav := v_krav || coalesce(zeus_flodesprov_krav_437(o.klart_nar), ''[]''::jsonb);  -- 437: flödesprov bakom spärren\n',
       '3d56266b469b5045ac4a32c4c02e6026'),
      ('public.zeus_projekt_innehallsprov_moln_400(uuid,text,jsonb)',
       E'  v_fakta := v_fakta || zeus_flodesprov_fakta_437(p_fakta);  -- 437: flödenas utfall\n',
       'ec36438794b7695351350e2b4af31879'),
      ('public.zeus_leveranskvitto_innehall_400(jsonb)',
       E'      when ''flode'' then  -- 437\n'
       || E'        if (f -> ''flode'' ->> (k ->> ''id'')) is distinct from ''true'' then\n'
       || E'          b := array_append(b, ''FLÖDE '' || (k ->> ''id'') || '' gick inte igenom på den publicerade sidan''\n'
       || E'                               || coalesce('': '' || (f -> ''flode_orsak'' ->> (k ->> ''id'')), ''''));\n'
       || E'        end if;\n'
       || E'      when ''flode_ogiltig'' then  -- 437\n'
       || E'        b := array_append(b, ''orderns FLÖDE-rader är ogiltiga eller tvetydiga'');\n',
       '8c35c080a7d80b77559249866d04644c')) v(f, rad, fore) loop
    v_def := pg_get_functiondef(to_regprocedure(r.f));
    if strpos(v_def, r.rad) > 0 then
      v_def := replace(v_def, r.rad, '');
      if md5(v_def) is distinct from r.fore then
        raise exception '437 rollback: % blir inte källan före 437 (md5 %). Ingenting ändrat.', r.f, md5(v_def);
      end if;
      execute v_def;
    end if;
  end loop;
end $rollback437$;
drop function if exists public.zeus_selftest_flodesprov_437();
drop function if exists public.zeus_flodesprov_fakta_437(jsonb);
drop function if exists public.zeus_flodesprov_krav_437(text[]);
drop function if exists public.zeus_flodesprov_regler_437(text[]);
delete from public.zeus_installningar where nyckel = 'flodesprov.aktiv';
