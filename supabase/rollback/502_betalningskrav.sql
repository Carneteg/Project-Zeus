-- I en transaktion, före återställning av 445. Skriv inte över senare ändringar.
do $undo$
declare
  fn constant regprocedure := 'public.zeus_order_provkrav_400(uuid)'::regprocedure;
  def text := pg_get_functiondef(fn);
begin
  if md5(def) = '1e8e55bc9a5d678e89c7d520b9905663' then
    execute replace(def, $b$  if v_alla ~* '(\mbetalning(?!s(?:vilja(?:n)?|kostnad(?:en|er(?:na)?)?)s?\M)|\mbetala\M|\mkassa\M|till kassan|checkout|\mköp\M|köpknapp|\mbeställ\M|förbeställ|stripe)'
     -- Utanför analysfallen är utfallet identiskt med 400/445.
     or (v_alla ~* '\mbetalning(?=s(?:vilja(?:n)?|kostnad(?:en|er(?:na)?)?)s?\M)' and exists (
       select 1 from regexp_split_to_table(v_alla, E'\n') r(rad)
       where rad ~* 'betal(?!nings(?:vilja(?:n)?|kostnad(?:en|er(?:na)?)?)s?\M)|köp|beställ|kassa|swish|klarna|paypal|varukorg|prenumerera|\mhandla\M'
         and rad !~* '^(?:(?:prototyp(?:en)?(?: har)? |sidan har )?(?:ingen|inga|inget|utan)(?: att)?[[:blank:]]+(?:(?:betal[-]?(?:länk|knapp|flöde|sida|funktion)|kassafunktion)(?:en|et|ar(?:na)?)?(?:[[:blank:]]+och[[:blank:]]+kassafunktion)?(?:[[:blank:]]+(?:i testet|finns|ska byggas))?|ta[[:blank:]]+(?:emot[[:blank:]]+)?betalt(?:[[:blank:]]+av besökaren)?)|betal[-]?(?:länk|knapp|flöde|sida|funktion)(?:en|et)?[[:blank:]]+ingår inte|(?:(?:vi[[:blank:]]+)?ska inte|(?:prova|testet görs) utan att)[[:blank:]]+ta[[:blank:]]+(?:emot[[:blank:]]+)?betalt(?:[[:blank:]]+av besökaren)?|betalningsvilja är inte verifierad och inget betalflöde finns)$'
     )) then$b$, $a$  if v_alla ~* '(\mbetalning|\mbetala\M|\mkassa\M|till kassan|checkout|\mköp\M|köpknapp|\mbeställ\M|förbeställ|stripe)' then$a$);
  end if;
  if md5(pg_get_functiondef(fn)) <> 'e4684e975dcee2511af4a8e9027466c7' then
    raise exception '502 kan inte återställas, provkraven har ändrats';
  end if;
end $undo$;
drop function if exists public.zeus_selftest_betalningskrav_502();
