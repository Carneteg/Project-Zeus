-- Kräver 445. Kör i en transaktion. Rör bara betalningsvillkoret i 400.
-- Analys av betalningsvilja och betalningskostnader är inte en beställning
-- av kassa. Behåll okända sammansättningar och varje annat köpkrav i samma rad.
do $install$
declare
  fn constant regprocedure := 'public.zeus_order_provkrav_400(uuid)'::regprocedure;
  def text := pg_get_functiondef(fn);
begin
  if md5(def) <> 'e4684e975dcee2511af4a8e9027466c7' then
    raise exception '502 kräver provkraven efter 445';
  end if;
  execute replace(def, $a$\mbetalning|\mbetala\M$a$, $b$\mbetalning(?!s(?:vilja(?:n)?|kostnad(?:en|er(?:na)?)?)s?\M)|\mbetala\M$b$);
  if md5(pg_get_functiondef(fn)) <> 'ed3307ddaf6cccace60b9563be514add' then
    raise exception '502 fick inte den förväntade definitionen';
  end if;
end $install$;

create function public.zeus_selftest_betalningskrav_502()
returns table(test text, ok boolean, detalj text)
language sql stable set search_path = public, pg_temp as $test$
  -- Pröva det installerade uttrycket utan att skapa order eller läsa projekt.
  with villkor as (
    select split_part(rad, '''', 2) as monster
    from regexp_split_to_table(pg_get_functiondef('public.zeus_order_provkrav_400(uuid)'::regprocedure), E'\n') r(rad)
    where strpos(rad, $a$if v_alla ~* '(\mbetalning$a$) > 0
  )
  select exempel, ((exempel ~* (select monster from villkor)) is not distinct from vantat),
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
    ('Lägg till checkout', true)
  ) t(exempel, vantat)
$test$;
revoke all on function public.zeus_selftest_betalningskrav_502() from public, anon, authenticated, service_role;
