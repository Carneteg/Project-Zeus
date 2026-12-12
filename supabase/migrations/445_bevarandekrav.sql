-- Idékö 47 (#1522). Ändra bara ordtolkningen efter de uttryckliga markörerna
-- och API-kraven. WEBBPROV, FLÖDE, frysta prov och mallens bevisvärde består.
-- Kräver 437. Kör hela filen i en transaktion.
create function public.zeus_nya_krav_445(p_texter text[])
returns text language sql immutable set search_path = public, pg_temp as $fn$
  -- Hoppa bara över hela påståenden med kända substantiv i en bevarandelista.
  -- Okända och blandade krav behåller 400:s strängare tolkning.
  with ord as (
    select '(?:(?:det |den |de |mallens |befintliga |tre |[0-9]+ )*'
      || '(?:korten|väntelistan|kontaktformuläret|formuläret|priserna|diagrammet|inloggningen|betalningen|data-zeus-proven|scriptreferenserna(?: \([a-z0-9., _-]+\))?))' as del
  ), satser as (
    select btrim(s) as rad, n, m
    from unnest(p_texter) with ordinality t(txt,n),
         regexp_split_to_table(txt, '[;\n]+|[.!?](?:[[:space:]]+|$)') with ordinality a(s,m)
  ), monster as (
    select del || '(?:(?:, | och | samt )' || del || ')*(?: i mallen)?' as lista,
           ' (?:oförändra(?:t|de?)|orörd[at]?)' as skick
    from ord
  ), kvar as (
    -- Dela bara vid tydligt nytt subjekt eller uppmaning. Ett gemensamt
    -- subjekt (”men ska skicka e-post”) ska fortfarande prövas.
    select n,m,regexp_replace(rad,
      '^(?:behåll ' || lista || skick || '|' || lista ||
      '(?: (?:ska vara|skall vara|är|lämnas|förblir)' || skick ||
      '| finns redan i mallen))(?:$|,? (?:och|men|samt) (?=(?:dagens |priserna |diagrammet |lägg till |skapa |bygg )))', '', 'i') as krav
    from satser cross join monster
  )
  select coalesce(string_agg(krav, E'\n' order by n,m), '')
  from kvar where krav <> ''
$fn$;
revoke all on function public.zeus_nya_krav_445(text[]) from public, anon, authenticated, service_role;

do $patch$
declare
  def text := pg_get_functiondef('public.zeus_order_provkrav_400(uuid)'::regprocedure);
  ankare constant text := $a$  if v_alla ~* '(\möre$a$;
begin
  if md5(def) <> '093d702fe09afbc457cefe6d71ebab91' or strpos(def, ankare) = 0 then
    raise exception '445 kräver provkraven efter 437';
  end if;
  execute replace(def, ankare, E'  v_alla := zeus_nya_krav_445(v_texter);\n' || ankare);
end $patch$;

create function public.zeus_selftest_bevarandekrav_445()
returns table(test text, ok boolean, detalj text)
language sql stable set search_path = public, pg_temp as $fn$
  select namn, zeus_nya_krav_445(rader) = vantat, vantat
  from (values
    ('Vatten PR 16', array['De tre korten, väntelistan, kontaktformuläret, de 9 data-zeus-proven och scriptreferenserna (zeus-besok.js, zeus-vantelista.js, zeus-kontakt.js) är oförändrade'], ''),
    ('Mall', array['Kontaktformuläret finns redan i mallen.'], ''),
    ('Nytt krav', array['Kontaktformuläret är oförändrat. Bygg ett nytt formulär.'], 'Bygg ett nytt formulär'),
    ('Blandat krav', array['Bygg formulär och låt priserna vara oförändrade'], 'Bygg formulär och låt priserna vara oförändrade')
  ) v(namn, rader, vantat)
$fn$;
revoke all on function public.zeus_selftest_bevarandekrav_445() from public, anon, authenticated, service_role;
