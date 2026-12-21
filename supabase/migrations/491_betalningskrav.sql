-- K4, efter 445. Endast implicit betalningskrav: ekonomiska mått är inte kassafunktioner.
-- Kör hela filen i en transaktion. Inga ändringar av lagrade prov eller kvitton.
create function public.zeus_betalningskrav_491(p_text text)
returns boolean language sql immutable strict set search_path = public, pg_temp as $fn$
  -- Behåll 400:s övriga träffar även i samma mening. Okända sammansättningar
  -- förblir krav. Förkorta inte texten som övriga kontroller läser.
  select p_text ~* '(\mbetalning(?!s(?:vilja(?:n)?|kostnad(?:en|er(?:na)?)?)s?\M)|\mbetala\M|\mkassa\M|till kassan|checkout|\mköp\M|köpknapp|\mbeställ\M|förbeställ|stripe)'
$fn$;
revoke all on function public.zeus_betalningskrav_491(text) from public, anon, authenticated, service_role;

do $patch$
declare
  def text := pg_get_functiondef('public.zeus_order_provkrav_400(uuid)'::regprocedure);
  fore constant text := $a$if v_alla ~* '(\mbetalning|\mbetala\M|\mkassa\M|till kassan|checkout|\mköp\M|köpknapp|\mbeställ\M|förbeställ|stripe)' then$a$;
begin
  if md5(def) <> 'e4684e975dcee2511af4a8e9027466c7' or strpos(def, fore) = 0 then
    raise exception '491: okänd provkravsfunktion, kräver 445';
  end if;
  execute replace(def, fore, 'if public.zeus_betalningskrav_491(v_alla) then');
end $patch$;

create function public.zeus_selftest_betalningskrav_491()
returns table(test text, ok boolean, detalj text)
language sql stable set search_path = public, pg_temp as $fn$
  select namn, public.zeus_betalningskrav_491(rad) is not distinct from vantat, rad
  from (values
    ('Ekonomi', 'Betalningsvilja och betalningskostnader', false),
    ('Böjningar', 'BETALNINGSVILJAN, betalningskostnad, betalningskostnaden och betalningskostnaderna.', false),
    ('Genitiv', 'Betalningsviljas, betalningsviljans, betalningskostnads, betalningskostnadens, betalningskostnaders och BETALNINGSKOSTNADERNAS effekter.', false),
    ('Blandat', 'Visa betalningskostnader och lägg till betalningsknapp', true),
    ('Självständigt krav', 'Ta emot betalning och visa betalningsvilja', true),
    ('Annan signal', 'Betalningsvilja: gå till kassan', true),
    ('Okänd sammansättning', 'Betalningskostnadsflöde', true)
  ) v(namn, rad, vantat)
$fn$;
revoke all on function public.zeus_selftest_betalningskrav_491() from public, anon, authenticated, service_role;
