-- I en transaktion, före återställning av 445. Skriv inte över senare ändringar.
do $undo$
declare
  fn constant regprocedure := 'public.zeus_order_provkrav_400(uuid)'::regprocedure;
  def text := pg_get_functiondef(fn);
begin
  if md5(def) = 'ed3307ddaf6cccace60b9563be514add' then
    execute replace(def, $b$\mbetalning(?!s(?:vilja(?:n)?|kostnad(?:en|er(?:na)?)?)s?\M)|\mbetala\M$b$, $a$\mbetalning|\mbetala\M$a$);
  end if;
  if md5(pg_get_functiondef(fn)) <> 'e4684e975dcee2511af4a8e9027466c7' then
    raise exception '502 kan inte återställas, provkraven har ändrats';
  end if;
end $undo$;
drop function if exists public.zeus_selftest_betalningskrav_502();
