-- Kör i en transaktion före eventuell återställning av 437.
do $rollback$
declare
  def text := pg_get_functiondef('public.zeus_order_provkrav_400(uuid)'::regprocedure);
  fore text := replace(def, E'  v_alla := zeus_nya_krav_445(v_texter);\n', '');
begin
  if md5(fore) <> '093d702fe09afbc457cefe6d71ebab91' then
    raise exception '445 återställning avbruten, provkraven har ändrats';
  end if;
  if fore <> def then execute fore; end if;
end $rollback$;
drop function if exists public.zeus_selftest_bevarandekrav_445();
drop function if exists public.zeus_nya_krav_445(text[]);
