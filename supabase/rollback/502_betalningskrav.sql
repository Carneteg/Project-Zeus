-- I en transaktion, före återställning av 445. Skriv inte över senare ändringar.
do $undo$
declare
  fn constant regprocedure := 'public.zeus_order_provkrav_400(uuid)'::regprocedure;
  def text := pg_get_functiondef(fn);
begin
  if md5(def) = '964297bc6df27c937537d076da84b532' then
    execute replace(def, $b$  if v_alla ~* '(\mbetalning(?!s(?:vilja(?:n)?|kostnad(?:en|er(?:na)?)?)s?\M)|\mbetala\M|\mkassa\M|till kassan|checkout|\mköp\M|köpknapp|\mbeställ\M|förbeställ|stripe)'
     -- Undanta bara hela, entydiga avgränsningar; en kontroll av saknad betalväg är ett krav.
     or exists (
       select 1 from regexp_split_to_table(v_alla, E'\n') r(rad)
       where rad ~* '\m(?:betal(?:länk(?:en|ar(?:na)?)?|knapp(?:en|ar(?:na)?)?)|ta(?:r|s)?[[:blank:]]+(?:emot[[:blank:]]+)?betalt)\M'
         and rad !~* '^(?:(?:ingen|inga)[[:blank:]]+betal(?:länk(?:en|ar(?:na)?)?|knapp(?:en|ar(?:na)?)?)(?:[[:blank:]]+ska[[:blank:]]+byggas)?|utan[[:blank:]]+betal(?:länk(?:en|ar(?:na)?)?|knapp(?:en|ar(?:na)?)?)|(?:(?:vi[[:blank:]]+)?ska[[:blank:]]+inte|(?:prova[[:blank:]]+)?utan[[:blank:]]+att)[[:blank:]]+ta[[:blank:]]+(?:emot[[:blank:]]+)?betalt)$'
     ) then$b$, $a$  if v_alla ~* '(\mbetalning|\mbetala\M|\mkassa\M|till kassan|checkout|\mköp\M|köpknapp|\mbeställ\M|förbeställ|stripe)' then$a$);
  end if;
  if md5(pg_get_functiondef(fn)) <> 'e4684e975dcee2511af4a8e9027466c7' then
    raise exception '502 kan inte återställas, provkraven har ändrats';
  end if;
end $undo$;
drop function if exists public.zeus_selftest_betalningskrav_502();
