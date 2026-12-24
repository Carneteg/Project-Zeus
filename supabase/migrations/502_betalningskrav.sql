-- Kräver 445 och 509. Kör i en transaktion. Rör bara betalningsvillkoret i 400.
-- Analys av betalningsvilja och betalningskostnader är inte en beställning
-- av kassa. Extra köpord prövas bara när ett analysord finns.
do $install$
declare
  fn constant regprocedure := 'public.zeus_order_provkrav_400(uuid)'::regprocedure;
  def text := pg_get_functiondef(fn);
begin
  if md5(def) <> 'd23762ebea71f99146403caf8072792d' then
    raise exception '502 kräver provkraven efter 509';
  end if;
  execute replace(def, $a$  if v_alla ~* '(\mbetalning|\mbetala\M|\mkassa\M|till kassan|checkout|\mköp\M|köpknapp|\mbeställ\M|förbeställ|stripe)' then$a$, $b$  if v_alla ~* '(\mbetalning(?!s(?:vilja(?:n)?|kostnad(?:en|er(?:na)?)?)s?\M)|\mbetala\M|\mkassa\M|till kassan|checkout|\mköp\M|köpknapp|\mbeställ\M|förbeställ|stripe)'
     -- Utanför analysfallen är utfallet identiskt med 400/445.
     or (v_alla ~* '\mbetalning(?=s(?:vilja(?:n)?|kostnad(?:en|er(?:na)?)?)s?\M)' and exists (
       select 1 from regexp_split_to_table(v_alla, E'\n') r(rad)
       where rad ~* 'betal(?!nings(?:vilja(?:n)?|kostnad(?:en|er(?:na)?)?)s?\M)|köp|beställ|kassa|swish|klarna|paypal|varukorg|prenumerera|\mhandla\M'
         and rad !~* '^(?:(?:prototyp(?:en)?(?: har)? |sidan har )?(?:ingen|inga|inget|utan)(?: att)?[[:blank:]]+(?:(?:betal[-]?(?:länk|knapp|flöde|sida|funktion)|kassafunktion)(?:en|et|ar(?:na)?)?(?:[[:blank:]]+och[[:blank:]]+kassafunktion)?(?:[[:blank:]]+(?:i testet|finns|ska byggas))?|ta[[:blank:]]+(?:emot[[:blank:]]+)?betalt(?:[[:blank:]]+av besökaren)?)|betal[-]?(?:länk|knapp|flöde|sida|funktion)(?:en|et)?[[:blank:]]+ingår inte|(?:(?:vi[[:blank:]]+)?ska inte|(?:prova|testet görs) utan att)[[:blank:]]+ta[[:blank:]]+(?:emot[[:blank:]]+)?betalt(?:[[:blank:]]+av besökaren)?|betalningsvilja är inte verifierad och inget betalflöde finns)$'
     )) then$b$);
  if md5(pg_get_functiondef(fn)) <> 'd707c810c600ea09f3f856cf5e55f8c0' then
    raise exception '502 fick inte den förväntade definitionen';
  end if;
end $install$;

create function public.zeus_selftest_betalningskrav_502()
returns table(test text, ok boolean, detalj text)
language sql stable set search_path = public, pg_temp as $test$
  -- Läs de installerade mönstren; inga order eller projektrader behövs.
  with villkor as (
    select max(split_part(rad, '''', 2)) filter (where strpos(rad, $a$if v_alla ~* '(\mbetalning$a$) > 0) as monster,
           max(split_part(rad, '''', 2)) filter (where strpos(rad, 'or (v_alla ~* ') > 0) as analys,
           max(split_part(rad, '''', 2)) filter (where strpos(rad, 'where rad ~* ') > 0) as kop,
           max(split_part(rad, '''', 2)) filter (where strpos(rad, 'and rad !~* ') > 0) as avgransning
    from regexp_split_to_table(pg_get_functiondef('public.zeus_order_provkrav_400(uuid)'::regprocedure), E'\n') r(rad)
  ),
  fall as (select exempel, fore, efter, zeus_nya_krav_445(array[exempel]) as ord from (values
    ('Verifiera betalningsvilja', true, false),
    ('Räkna bort drift- och BETALNINGSKOSTNADER.', true, false),
    ('Betalningsviljan, betalningskostnad, betalningskostnaden och betalningskostnaderna', true, false),
    ('Betalningsviljas, betalningsviljans, betalningskostnads, betalningskostnadens, betalningskostnaders och BETALNINGSKOSTNADERNAS effekter.', true, false),
    ('Betalningskostnadsflöde', true, true),
    ('Betalningsvilja och betalning', true, true),
    ('Visa betalningskostnader och en betalningslänk', true, true),
    ('Betala här', true, true),
    ('Visa kassa', true, true),
    ('Köp via Stripe', true, true),
    ('Lägg till checkout', true, true),
    ('Testa betalningsviljan på 49 kr med en betallänk', true, true),
    ('Testa betalningsviljan på 49 kr med en betalknapp', true, true),
    ('Mät betalningsvilja: ta betalt med Swish, 49 kr', true, true),
    ('Visa BETALLÄNKEN och testa betalknapparna', false, false),
    ('Ingen betallänk. Utan betalknappar. Vi ska inte ta betalt.', false, false),
    ('Ingen betallänk, men bygg en betalknapp', false, false),
    ('Prova utan att ta betalt', false, false),
    ('Mät betalningsviljan på 49 kr. Provresultat utan betallänk ska underkännas.', true, true),
    ('Mät betalningsviljan på 49 kr. Ingen betallänk får saknas på prissidan.', true, true),
    ('Mät betalningsvilja. Ta emot betalt med Swish, 49 kr.', true, true),
    ('Testa betalningsviljan på 49 kr med ett betalflöde', true, true),
    ('Testa betalningsviljan på 49 kr med en betalsida', true, true),
    ('Testa betalningsviljan på 49 kr med en betalfunktion', true, true),
    ('Testa betalningsviljan på 49 kr med en betal-länk', true, true),
    ('Testa betalningsviljan: besökaren ska kunna köpa för 49 kr', true, true),
    ('Testa betalningsviljan: besökaren köper för 49 kr', true, true),
    ('Testa betalningsviljan: besökaren ska kunna beställa för 49 kr', true, true),
    ('Mät betalningsvilja: ta 49 kr betalt med Swish', true, true),
    ('Mät betalningsvilja. Då tar vi betalt 49 kr', true, true),
    ('Mät betalningsvilja: besökaren betalar 49 kr', true, true),
    ('Mät betalningsvilja: 49 kr betalas med kort', true, true),
    ('Testa betalningsviljan på 49 kr med Swish', true, true),
    ('Testa betalningsviljan: ta emot 49 kr via Swish', true, true),
    ('Mät betalningsvilja med en köplänk', true, true),
    ('Mät betalningsvilja med ett köpflöde', true, true),
    ('Ingen betallänk i testet', false, false),
    ('Sidan har ingen betallänk', false, false),
    ('Prototyp utan betallänk', false, false),
    ('Prototyp utan betalknapp och kassafunktion', false, false),
    ('Betallänk ingår inte', false, false),
    ('Testet görs utan att ta betalt av besökaren', false, false),
    ('Sidan har en betallänk', false, false),
    ('Ingen betalning tas ut', true, true),
    ('Ingen betalning i testet', true, true),
    ('Inget köp genomförs', true, true),
    ('Ingen betalning i testet, men sidan ska ha en betallänk', true, true),
    ('Betalningsvilja är inte verifierad', true, false),
    ('Redovisa betalningskostnader', true, false),
    ('Prototypen har inget betalflöde. Verifiera betalningsvilja', true, false),
    ('Betalningsvilja är inte verifierad och inget betalflöde finns', true, false),
    ('Mät betalningsviljan. Sidan har ingen betallänk', true, false),
    ('Mät betalningsviljan. Testet görs utan att ta betalt av besökaren', true, false),
    ('Ingen betallänk, men bygg en betalknapp. Mät betalningsvilja.', true, true),
    ('Mät betalningsvilja. Ingen betallänk. Ta betalt med Swish.', true, true),
    ('Betalningskostnad. Ska kunna betala.', true, true),
    ('Testa betalningsviljan på 49 kr med kortbetalning', true, true),
    ('Testa betalningsviljan med en Swishbetalning', true, true),
    ('Testa betalningsviljan med en engångsbetalning', true, true),
    ('Testa betalningsviljan med förskottsbetalning', true, true),
    ('Testa betalningsviljan. Fakturabetalning ska kunna väljas', true, true),
    ('Testa betalningsviljan. Köpet på 49 kr ska gå att slutföra', true, true),
    ('Testa betalningsviljan. Besökaren kan slutföra köpet', true, true),
    ('Testa betalningsviljan med en köpsida', true, true),
    ('Testa betalningsviljan med en köpfunktion', true, true),
    ('Testa betalningsviljan med ett köpformulär', true, true),
    ('Testa betalningsviljan: besökaren har köpt för 49 kr', true, true),
    ('Testa betalningsviljan med ett testköp på 49 kr', true, true),
    ('Testa betalningsviljan med ett provköp på 49 kr', true, true),
    ('Testa betalningsviljan. Kassan visar 49 kr', true, true),
    ('Testa betalningsviljan med ett kassaflöde', true, true),
    ('Testa betalningsviljan med en kassasida', true, true),
    ('Visa betalningskostnaden i kassan', true, true),
    ('Testa betalningsviljan med en swishknapp', true, true),
    ('Testa betalningsviljan. Besökaren kan swisha', true, true),
    ('Testa betalningsviljan med Klarna', true, true),
    ('Testa betalningsviljan med PayPal', true, true),
    ('Testa betalningsviljan med en varukorg', true, true),
    ('Testa betalningsviljan: besökaren kan förhandsbeställa', true, true),
    ('Testa betalningsviljan: besökaren kan prenumerera', true, true),
    ('Testa betalningsviljan: besökaren ska kunna handla för 49 kr', true, true),
    ('Redovisa betalningskostnaderna. Kortbetalningen ska fungera.', true, true),
    ('Mät betalningsviljan. Testköpet ska gå att slutföra.', true, true),
    ('Mät betalningsviljan med en kassavy.', true, true)
  ) t(exempel, fore, efter))
  select exempel, monster is not null and analys is not null and kop is not null and avgransning is not null
      and (ord ~* $main$(\mbetalning|\mbetala\M|\mkassa\M|till kassan|checkout|\mköp\M|köpknapp|\mbeställ\M|förbeställ|stripe)$main$) = fore
      and (ord ~* monster or (ord ~* analys and exists (
        select 1 from regexp_split_to_table(ord, E'\n') r(rad)
        where rad ~* kop and rad !~* avgransning
      ))) = efter,
    format('main=%s, 502=%s', fore, efter)
  from fall cross join villkor
$test$;
revoke all on function public.zeus_selftest_betalningskrav_502() from public, anon, authenticated, service_role;
