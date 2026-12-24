-- Kräver 445. Kör i en transaktion. Rör bara betalningsvillkoret i 400.
-- Analys av betalningsvilja och betalningskostnader är inte en beställning
-- av kassa. Behåll okända sammansättningar. Fånga betallänk, betalknapp och
-- ta betalt även när ett analysord står i samma krav.
do $install$
declare
  fn constant regprocedure := 'public.zeus_order_provkrav_400(uuid)'::regprocedure;
  def text := pg_get_functiondef(fn);
begin
  if md5(def) <> 'e4684e975dcee2511af4a8e9027466c7' then
    raise exception '502 kräver provkraven efter 445';
  end if;
  execute replace(def, $a$  if v_alla ~* '(\mbetalning|\mbetala\M|\mkassa\M|till kassan|checkout|\mköp\M|köpknapp|\mbeställ\M|förbeställ|stripe)' then$a$, $b$  if v_alla ~* '(\mbetalning(?!s(?:vilja(?:n)?|kostnad(?:en|er(?:na)?)?)s?\M)|\mbetala\M|\mkassa\M|till kassan|checkout|\mköp\M|köpknapp|\mbeställ\M|förbeställ|stripe)'
     -- Undanta bara hela, entydiga avgränsningar; en kontroll av saknad betalväg är ett krav.
     or exists (
       select 1 from regexp_split_to_table(v_alla, E'\n') r(rad)
       where rad ~* '\m(?:betal(?:länk(?:en|ar(?:na)?)?|knapp(?:en|ar(?:na)?)?)|ta(?:r|s)?[[:blank:]]+(?:emot[[:blank:]]+)?betalt)\M'
         and rad !~* '^(?:(?:ingen|inga)[[:blank:]]+betal(?:länk(?:en|ar(?:na)?)?|knapp(?:en|ar(?:na)?)?)(?:[[:blank:]]+ska[[:blank:]]+byggas)?|utan[[:blank:]]+betal(?:länk(?:en|ar(?:na)?)?|knapp(?:en|ar(?:na)?)?)|(?:(?:vi[[:blank:]]+)?ska[[:blank:]]+inte|(?:prova[[:blank:]]+)?utan[[:blank:]]+att)[[:blank:]]+ta[[:blank:]]+(?:emot[[:blank:]]+)?betalt)$'
     ) then$b$);
  if md5(pg_get_functiondef(fn)) <> '964297bc6df27c937537d076da84b532' then
    raise exception '502 fick inte den förväntade definitionen';
  end if;
end $install$;

create function public.zeus_selftest_betalningskrav_502()
returns table(test text, ok boolean, detalj text)
language sql stable set search_path = public, pg_temp as $test$
  -- Pröva det installerade uttrycket utan att skapa order eller läsa projekt.
  with villkor as (
    select max(split_part(rad, '''', 2)) filter (where strpos(rad, $a$if v_alla ~* '(\mbetalning$a$) > 0) as monster,
           max(split_part(rad, '''', 2)) filter (where strpos(rad, 'where rad ~* ') > 0) as nya,
           max(split_part(rad, '''', 2)) filter (where strpos(rad, 'and rad !~* ') > 0) as avgransning
    from regexp_split_to_table(pg_get_functiondef('public.zeus_order_provkrav_400(uuid)'::regprocedure), E'\n') r(rad)
  )
  select exempel, (monster is not null and nya is not null and avgransning is not null and
         ((exempel ~* monster or exists (
           select 1 from regexp_split_to_table(zeus_nya_krav_445(array[exempel]), E'\n') r(rad)
           where rad ~* nya and rad !~* avgransning
         )) is not distinct from vantat)),
         case when vantat then 'betalning krävs' else 'endast analys' end
  from (values
    ('Verifiera betalningsvilja', false),
    ('Räkna bort drift- och BETALNINGSKOSTNADER.', false),
    ('Betalningsviljan, betalningskostnad, betalningskostnaden och betalningskostnaderna', false),
    ('Betalningsviljas, betalningsviljans, betalningskostnads, betalningskostnadens, betalningskostnaders och BETALNINGSKOSTNADERNAS effekter.', false),
    ('Betalningskostnadsflöde', true),
    ('Betalningsvilja och betalning', true),
    ('Visa betalningskostnader och en betalningslänk', true),
    ('Betala här', true),
    ('Visa kassa', true),
    ('Köp via Stripe', true),
    ('Lägg till checkout', true),
    ('Testa betalningsviljan på 49 kr med en betallänk', true),
    ('Testa betalningsviljan på 49 kr med en betalknapp', true),
    ('Mät betalningsvilja: ta betalt med Swish, 49 kr', true),
    ('Visa BETALLÄNKEN och testa betalknapparna', true),
    ('Ingen betallänk. Utan betalknappar. Vi ska inte ta betalt.', false),
    ('Ingen betallänk, men bygg en betalknapp', true),
    ('Prova utan att ta betalt', false),
    ('Mät betalningsviljan på 49 kr. Provresultat utan betallänk ska underkännas.', true),
    ('Mät betalningsviljan på 49 kr. Ingen betallänk får saknas på prissidan.', true),
    ('Mät betalningsvilja. Ta emot betalt med Swish, 49 kr.', true)
  ) t(exempel, vantat) cross join villkor
$test$;
revoke all on function public.zeus_selftest_betalningskrav_502() from public, anon, authenticated, service_role;
