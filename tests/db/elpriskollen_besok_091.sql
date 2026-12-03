-- Isolerat mottagarprov. Kör mot en kastbar PG16-bas med ordinarie migrationer.
\set ON_ERROR_STOP on
select current_database() ~ '^zeus_selftest(_[A-Za-z0-9_]+)?$' as lokal \gset
\if :lokal
\else
do $$ begin raise exception 'Provet kräver en kastbar zeus_selftest-databas'; end $$;
\endif

begin;
do $prov$
declare
  projekt constant uuid := '91000000-0000-4000-8000-000000000001';
  slug constant text := 'elpriskollen-fixtur';
  alias_url constant text := 'https://zeus-elpriskollen-fixtur.vercel.app/';
  deployment_url constant text := 'https://elpriskollen-fixtur-fixed-3xy.vercel.app/';
  kalla constant text := 'zeus-helhetsprov';
  markor constant text := replace(gen_random_uuid()::text, '-', '');
  utm_markor constant jsonb := jsonb_build_object('source', kalla, 'content', markor);
  markerad_url constant text := alias_url || '?utm_source=' || kalla || '&utm_content=' || markor;
  agaransprak constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  startad constant timestamptz := transaction_timestamp();
  radantal integer;
  besoks_id bigint;
  svar jsonb;
begin
  perform set_config('request.jwt.claims', agaransprak, true);
  insert into board_projects (id, name, slug, thesis, status, phase)
  values (projekt, 'Isolerat Elpriskollen-mottagarprov', slug, 'Fixtur, körs utan nätverk.', 'aktiv', 'Bygge');
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.projekt_fn', '1', true);
  insert into zeus_projektbyggen (project_id, slug, vercel_projekt, url, publicerad_at)
  values (projekt, slug, 'prj_fixtur_elpris', rtrim(alias_url, '/'), now());
  perform set_config('zeus.projekt_fn', '', true);

  set local role service_role;
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  svar := zeus_besok_registrera(slug, 'sidvisning', deployment_url, null, utm_markor, null, '198.51.100.91', 'Chrome');
  if svar ->> 'sparad' is distinct from 'false' then
    raise exception 'En oregistrerad Vercel-värd godkändes i 091';
  end if;
  raise notice 'SIMULERAT PG16 091: den oregistrerade deploymentvärden nekades';
  svar := zeus_besok_registrera(slug, 'sidvisning', markerad_url, null, utm_markor, null, '198.51.100.91', 'Chrome');
  if svar ->> 'sparad' is distinct from 'true' then
    raise exception '091 registrerade inte den isolerade sidvisningen';
  end if;

  set local role authenticated;
  perform set_config('request.jwt.claims', agaransprak, true);
  select count(*), min(id) into radantal, besoks_id
    from zeus_projekt_besok
   where project_id = projekt and typ = 'sidvisning' and sokvag = '/'
     and utm ->> 'source' = kalla and utm ->> 'content' = markor
     and created_at between startad and clock_timestamp();
  if radantal <> 1 or besoks_id is null or besoks_id <= 0 then
    raise exception 'Ägarens läskvitto saknar exakt en projekt- och tidsbunden rad med positivt id';
  end if;
  if (select id from zeus_projekt_besok where project_id = projekt and utm ->> 'content' = markor)
     is distinct from besoks_id then
    raise exception 'Ägarens omläsning tappade radens id';
  end if;
  raise notice 'SIMULERAT PG16 091: exakt en sidvisning sparad och läsbar för ägaren med id %, matchande projekt, sökväg och tidsfönster', besoks_id;

  set local role service_role;
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  perform zeus_besok_registrera(slug, 'sidvisning', markerad_url, null, utm_markor, null, '198.51.100.91', 'Chrome');
  set local role authenticated;
  perform set_config('request.jwt.claims', agaransprak, true);
  if (select count(distinct id) from zeus_projekt_besok where project_id = projekt and utm ->> 'content' = markor) <> 2 then
    raise exception 'En upprepad sidvisning gav oväntad radmängd';
  end if;
  raise notice 'SIMULERAT PG16 091: en upprepad sidvisning skapar två olika id; kontrollen måste kräva exakt en rad';
end $prov$;
rollback;
