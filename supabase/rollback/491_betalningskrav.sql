-- Kör i en transaktion före eventuell återställning av 445.
do $rollback$
declare
  def text := pg_get_functiondef('public.zeus_order_provkrav_400(uuid)'::regprocedure);
  fore text := replace(def, 'if public.zeus_betalningskrav_491(v_alla) then',
    $a$if v_alla ~* '(\mbetalning|\mbetala\M|\mkassa\M|till kassan|checkout|\mköp\M|köpknapp|\mbeställ\M|förbeställ|stripe)' then$a$);
begin
  if md5(fore) <> 'e4684e975dcee2511af4a8e9027466c7' then
    raise exception '491: senare ändring i provkraven, återställningen avbruten';
  end if;
  if fore <> def then execute fore; end if;
end $rollback$;
drop function if exists public.zeus_selftest_betalningskrav_491();
drop function if exists public.zeus_betalningskrav_491(text);
