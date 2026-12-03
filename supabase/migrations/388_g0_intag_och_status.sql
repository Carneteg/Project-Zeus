-- 388: G0, intaget och statusen (Codex G0-simulering 2026-12-01: B13, B15 och B10). Tekniska blockers enligt kanon
-- 2026-12-01 i AGENTS.md ("zeus skall lösa blockers av teknisk grund själv"); B10 följer ägarbeslutet 2026-11-27
-- ordagrant i docs/zeus/AGARBESLUT.md: "Zeus sköter steget till bygge." B5 (publicera förvalt) är en klientändring i
-- samma PR och rör inte databasen.
--
-- Läget i drift 2026-12-01 (läst med SELECT, inget skrivet):
--   B13  Två uppladdningar av samma mening (egen_ide.txt, 100 byte, samma eTag f2ceeba1…) med olika filvägar och 20,8 s
--        mellanrum blev två underlag och två uppdrag. zeus_ide_underlag_skicka (110, med 385:s mål) nekar bara samma filväg.
--   B15  Elpriskollen har klara leveranskvitton (376) för alla tre delar i byggplan v3, men zeus_projektbyggen står på
--        vantar utan senaste_commit och klar_at. Ingenting skriver projektbygget när kvittona blir klara: 376 rör med
--        avsikt bara url, och 143:s slutgrind (zeus_projekt_klar) gäller det gamla uppdragsspåret (081).
--   B10  zeus_steg_auto_max() = 1 (357, valet 2026-11-25) gör Validering -> Bygge till en ägarfråga. Tobias ersatte valet
--        2026-11-27: "Zeus sköter steget till bygge." 357 ändrades aldrig efter det.
--
-- 388 gör, och inget annat:
--   1. B13: zeus_ide_underlag_skicka(text,text) är 385:s definition ordagrant med tre tillägg:
--      a. ett valfritt begärande-ID (se 2): finns ett underlag med samma ID ges det tillbaka, före alla andra kontroller
--         utom ägarkravet, och ett nytt underlag sparar ID:t;
--      b. efter kontrollen av samma filväg och före dygnets tak: samma ägare (storage.objects.owner) och samma innehåll
--         (lagringens eTag och storlek, zeus_ide_underlag_innehall_388) ger det befintliga underlaget tillbaka, om dess
--         uppdrag inte är avslutat och underlaget väntar eller är yngre än tio minuter (zeus_ide_underlag_fonster_388),
--         eller om det har blivit en idé som fortfarande analyseras. Svaret är samma underlag (samma id, uppdrag och
--         sokvag) med aterbrukad = true;
--         inget nytt underlag, inget nytt uppdrag. Arkiverade underlag (300) räknas inte;
--      c. ett rådgivande lås per arbetsyta gör kontrollen och insättningen till en sak åt gången.
--      Den nya filen i lagringen pekas inte ut av något underlag; klienten tar bort den (ägarens raderingsregel, 122),
--      men bara när svarets sokvag skiljer sig från den uppladdade (en omsändning med samma filväg och begärande-ID).
--   2. zeus_ide_underlag_skicka(p_sokvag text, p_anteckning text, p_begaran_id uuid): samma anrop med ett begärande-ID.
--      Security invoker: den sätter bara transaktionens inställning zeus.ide_underlag_begaran och anropar (1); ägarkravet,
--      kontrollerna och rättigheterna är (1):s. Utan standardvärden, så att ett anrop med två argument är entydigt.
--      Kolumnen zeus_ide_underlag.begaran_id (unik när den finns) är ny; befintliga rader får null.
--   3. B15: triggern zeus_projektbygge_klar_388 (after insert or update of status på zeus_projekt_leveranskvitton). När ett
--      kvitto blir klart och projektets aktiva plan (senaste versionen med status godkand eller klar) har ett klart kvitto
--      för varje del, sätts zeus_projektbyggen till klar med senaste_commit = det senast klara kvittots mergad_sha och
--      klar_at = dess klar_at; en tom sammanfattning fylls. Ett projektbygge som redan är klart med en senare leverans
--      lämnas. Ett fel stoppar aldrig kvittot: det loggas som projektbygge388_fel i agent_events.
--      Historiska rader rörs inte: Elpriskollens kvitton blev klara före 388 och dess projektbygge står kvar på vantar.
--      En engångsrättning skriver befintliga rader och kräver Tobias; den finns inte i 388 (docs/reviews/FELRAPPORT-388.md).
--   4. B10: zeus_steg_auto_max() blir 2 (230:s värde): Zeus höjer själv Idé -> Validering och Validering -> Bygge (klass A,
--      loggat i zeus_sjalvandring, kan ångras med zeus_sjalvandring_angra). Lansering och uppåt är oförändrat klass B: en
--      fråga i beslutskön. zeus_steg_auto, zeus_fasgrind_svep och zeus_steg_verkstall ändras inte. Funktioner som läser
--      zeus_steg_auto_max() och därför påverkas: zeus_steg_auto (höjer nu också till Bygge), zeus_beteende_fas_fast (262:s
--      vakt, räknar nu också Validering) och de tre självtester som 357 skrev för valet 2026-11-25. Exakta textersättningar
--      (som 367): zeus_selftest_nasta_steg_230 (del 5), zeus_selftest_beteende_262 (del 5 och 6) och
--      zeus_selftest_fasgrind_357 (del 8) prövar ägarbeslutet 2026-11-27, och zeus_beteende_fas_fast räknar bara projekt
--      vars grind är grön och som inte har en öppen begäran (vantar eller ja) i zeus_cell_styrning: ett projekt som står
--      still av ett rött krav (till exempel rökprovets sandlåda) eller väntar på ägaren är inte ett fel i Zeus.
-- Inte ändrat: 385:s övriga funktioner, dygnets tak, nödstoppet, filkontrollerna, 376:s kvitto och bedömning, 143:s
-- slutgrind, grinden, frågan om Lansering och ägarens rätt att ångra. Inga data skrivs vid installationen.
--
-- Följder att känna till: (3) ett klart projektbygge får marknadsuppdrag i stället för bygguppdrag i 081:s
-- uppdragsväg (zeus_projekt_dispatch) om mandatet tillåter organiskt; (4) väntande ägarfrågor om Validering -> Bygge
-- (status vantar eller ja) står kvar och håller projektet tills ägaren svarar eller frågan blir inaktuell (zeus_steg_auto
-- hoppar över ett projekt med en öppen begäran).
--
-- Ersätts (md5(prosrc) i en PG16-kedja i driftens ordning med 385 före 388; före-värdena är lästa i drift 2026-12-01
-- med SELECT, utom zeus_ide_underlag_skicka som i drift har 110:s e13427cf6571d741fe0606dddd84840c tills 385 är driftsatt):
--   zeus_ide_underlag_skicka(text,text)   60a3ba269daef67e3a526dc185f64aee (385) -> 59bc1c207cb703a481148d163925cdaa
--   zeus_steg_auto_max()                  6ebceba1516d1b8c52d508dc3039fc26 (357) -> 101ae94b5c6da3fa9122a65a0470e525
--   zeus_selftest_nasta_steg_230()        dc71c8c17eac7c07079d1cdc8abda690 (357) -> 941d49cacae9f1c89c01ddeda4b28f6a
--   zeus_selftest_beteende_262()          50dfc26ad3aa41f68f3867770dd4714f (357) -> 7e4298251107c0658dfd6fd57416df7d
--   zeus_selftest_fasgrind_357()          b85b98d47c80000bbd2a6b5cfd6b4eaf (357) -> c5cd8ec892a5e406af0afa7065facf4e
--   zeus_beteende_fas_fast(uuid[],timestamptz) a105eaa4a0fe6a706a5935e507471cfa (262) -> 38dcdff87c9688eeeb1a36b1d5cf022c
-- Kontrollerade, oförändrade: zeus_steg_auto(uuid) 60d56c9845ad99ce8b076c0b51343608, zeus_fasgrind_svep()
-- 02b3b2e66292394befdcf0ecb5f53d33, zeus_projekt_leveranskvitto_bedom(uuid) 52987d6f147a6769d2c502300d2346e4 (376) eller
-- daf6d9aa9fd58104c0829eba7e07dfa9 (387 på 376; bara läsning, 388 ändrar den inte), vyn
-- zeus_cell_styrning md5(pg_get_viewdef) 700843e1d327d25255a9e951d1a3dd7c (357).
-- Ägare, ACL, säkerhet, volatilitet och search_path står kvar för de ersatta funktionerna (create or replace och execute av
-- pg_get_functiondef). Nya funktioner har fast search_path; bara den nya anropsformen (2) kan anropas, och bara av
-- authenticated (security invoker, ingen ny security definer-funktion för API-rollerna).
-- Kräver: 110, 300, 376, 385 (i drift före 388) och 230/357. Kontrollen överst stoppar vid en annan källa innan något ändras.
-- Återställning: supabase/rollback/388_g0_intag_och_status.sql. Prov: tests/db/g0_388.sh, tests/db/g0_388.sql och
-- tests/test_migration_388.py. Självtest: select * from zeus_selftest_g0_388();

-- ================================================================ kontroll överst, innan något ändras
do $kontroll388$
declare
  r record;
  v_bedom text;
begin
  if to_regprocedure('public.zeus_selftest_g0_388()') is not null
     or to_regprocedure('public.zeus_ide_underlag_skicka(text,text,uuid)') is not null
     or to_regprocedure('public.zeus_projektbygge_klar_388(uuid)') is not null then
    raise exception '388: redan installerad';
  end if;
  if to_regprocedure('public.zeus_ide_agarkort_385(jsonb)') is null then
    raise exception '388: 385 saknas; 385 installeras före 388';
  end if;
  for r in select * from (values
      ('public.zeus_ide_underlag_skicka(text,text)', '60a3ba269daef67e3a526dc185f64aee'),
      ('public.zeus_steg_auto_max()', '6ebceba1516d1b8c52d508dc3039fc26'),
      ('public.zeus_selftest_nasta_steg_230()', 'dc71c8c17eac7c07079d1cdc8abda690'),
      ('public.zeus_selftest_beteende_262()', '50dfc26ad3aa41f68f3867770dd4714f'),
      ('public.zeus_selftest_fasgrind_357()', 'b85b98d47c80000bbd2a6b5cfd6b4eaf'),
      ('public.zeus_steg_auto(uuid)', '60d56c9845ad99ce8b076c0b51343608'),
      ('public.zeus_fasgrind_svep()', '02b3b2e66292394befdcf0ecb5f53d33'),
      ('public.zeus_beteende_fas_fast(uuid[],timestamptz)', 'a105eaa4a0fe6a706a5935e507471cfa')) x(fn, fore) loop
    if (select md5(prosrc) from pg_proc where oid = to_regprocedure(r.fn)) is distinct from r.fore then
      raise exception '388: oväntad källa för % före installation', r.fn;
    end if;
  end loop;
  -- Läsgrind: 388 läser leveransbedömningen men ändrar den inte. CI:s byggordning lägger 387 före 388, så både 376:s
  -- källa och 387:s källa på 376 godtas; null och andra källor stoppar.
  v_bedom := (select md5(prosrc) from pg_proc where oid = to_regprocedure('public.zeus_projekt_leveranskvitto_bedom(uuid)'));
  if v_bedom is null or v_bedom not in ('52987d6f147a6769d2c502300d2346e4', 'daf6d9aa9fd58104c0829eba7e07dfa9') then
    raise exception '388: oväntad källa för public.zeus_projekt_leveranskvitto_bedom(uuid) före installation';
  end if;
  if md5(pg_get_viewdef('public.zeus_cell_styrning'::regclass)) is distinct from '700843e1d327d25255a9e951d1a3dd7c' then
    raise exception '388: oväntad källa för vyn zeus_cell_styrning före installation';
  end if;
  if to_regclass('public.zeus_projekt_leveranskvitton') is null or to_regclass('public.zeus_projektbyggen') is null
     or to_regclass('storage.objects') is null then
    raise exception '388: zeus_projekt_leveranskvitton (376), zeus_projektbyggen (081) eller storage.objects saknas';
  end if;
  if (select count(*) from information_schema.columns where table_schema = 'public' and table_name = 'zeus_ide_underlag'
        and column_name in ('arkiverad_at', 'begaran_id')) <> 1 then
    raise exception '388: zeus_ide_underlag har inte 300:s kolumner (eller har redan begaran_id)';
  end if;
end
$kontroll388$;

-- ================================================================ 1. intaget utan dubbletter (B13)
alter table public.zeus_ide_underlag add column begaran_id uuid;
create unique index zeus_ide_underlag_begaran_388 on public.zeus_ide_underlag (begaran_id) where begaran_id is not null;
comment on column public.zeus_ide_underlag.begaran_id is
  'Klientens begärande-ID (388): samma ID ger samma underlag tillbaka. Valfritt; null för underlag utan ID.';

create function public.zeus_ide_underlag_fonster_388()
returns interval language sql immutable set search_path = public, pg_temp as $$
  select interval '10 minutes'
$$;

-- Lagringens innehållsnyckel: eTag (md5 av filen vid en vanlig uppladdning) och storlek. Null när eTag saknas.
create function public.zeus_ide_underlag_innehall_388(p_meta jsonb)
returns text language sql immutable set search_path = public, pg_temp as $$
  select case
    when lower(btrim(coalesce(p_meta ->> 'eTag', ''), '" ')) ~ '^[0-9a-f]{32}(-[0-9]+)?$'
         and coalesce(p_meta ->> 'size', '') ~ '^[0-9]{1,12}$'
      then lower(btrim(p_meta ->> 'eTag', '" ')) || ':' || (p_meta ->> 'size')
  end
$$;

-- Ett befintligt underlag med samma ägare och samma innehåll som filen p_sokvag, som ska ges tillbaka i stället för ett
-- nytt: väntande på ett uppdrag som inte är avslutat, yngre än fönstret med ett uppdrag som inte är avslutat, eller en
-- idé som fortfarande analyseras. Ett underlag vars uppdrag har avslutats eller misslyckats ges aldrig tillbaka.
create function public.zeus_ide_underlag_lika_388(p_sokvag text)
returns uuid language sql stable set search_path = public, pg_temp as $$
  select u.id
    from storage.objects n
    join storage.objects o on o.bucket_id = n.bucket_id and o.name <> n.name
                          and o.owner is not distinct from n.owner
                          and zeus_ide_underlag_innehall_388(o.metadata) = zeus_ide_underlag_innehall_388(n.metadata)
    join zeus_ide_underlag u on u.sokvag = o.name
    left join agent_tasks t on t.id = u.task_id
    left join zeus_ideer i on i.id = u.ide_id
   where n.bucket_id = 'zeus-ideunderlag' and n.name = p_sokvag
     and u.arkiverad_at is null
     and ((t.status is not null and t.status not in ('completed', 'failed', 'cancelled', 'done_test')
           and (u.status = 'vantar' or u.created_at > now() - zeus_ide_underlag_fonster_388()))
          or (u.status = 'ide_skapad' and i.status = 'analys'))
   order by u.created_at desc, u.id
   limit 1
$$;

revoke all on function public.zeus_ide_underlag_fonster_388() from public, anon, authenticated, service_role;
revoke all on function public.zeus_ide_underlag_innehall_388(jsonb) from public, anon, authenticated, service_role;
revoke all on function public.zeus_ide_underlag_lika_388(text) from public, anon, authenticated, service_role;

-- 385:s definition ordagrant utom tre tillägg märkta 388 (begärande-ID, samma innehåll, låset) och kolumnen begaran_id
-- i insert. Rättigheterna (110: bara authenticated) behålls av create or replace.
create or replace function public.zeus_ide_underlag_skicka(p_sokvag text, p_anteckning text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o record;
  v_ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  v_filnamn text;
  v_typ text;
  v_mime text;
  v_vantad text;
  v_storlek bigint;
  v_id uuid;
  v_task uuid;
  per_dygn int := (zeus_installning('ide.underlag_per_dygn') #>> '{}')::int;
  v_begaran uuid := nullif(current_setting('zeus.ide_underlag_begaran', true), '')::uuid;
  v_samma zeus_ide_underlag;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren lämnar ett underlag';
  end if;
  -- 388: samma begärande-ID ger samma underlag tillbaka (en omsändning skapar inget nytt uppdrag).
  if v_begaran is not null then
    perform pg_advisory_xact_lock(hashtextextended('zeus_ide_underlag_begaran:' || v_begaran::text, 0));
    select * into v_samma from zeus_ide_underlag where begaran_id = v_begaran;
    if found then
      return jsonb_build_object('underlag_id', v_samma.id, 'task_id', v_samma.task_id, 'status', v_samma.status,
                                'aterbrukad', true, 'sokvag', v_samma.sokvag);
    end if;
  end if;
  if (zeus_installning('nodstopp') #>> '{}')::boolean is true then
    raise exception 'zeus_spärr: nödstoppet är på; inga nya uppdrag';
  end if;
  if coalesce(p_sokvag, '') !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[A-Za-z0-9][A-Za-z0-9._-]{0,199}$' then
    raise exception 'zeus_spärr: sökvägen ska vara <uuid>/<filnamn> med bara a–z, 0–9, punkt, bindestreck och understreck';
  end if;
  if length(coalesce(p_anteckning, '')) > 500 then
    raise exception 'zeus_spärr: anteckningen är högst 500 tecken';
  end if;
  select name, metadata into o from storage.objects where bucket_id = 'zeus-ideunderlag' and name = p_sokvag;
  if not found then
    raise exception 'zeus_spärr: filen finns inte i zeus-ideunderlag';
  end if;
  v_filnamn := split_part(p_sokvag, '/', 2);
  v_typ := lower(substring(v_filnamn from '\.([A-Za-z]+)$'));
  v_mime := lower(split_part(coalesce(o.metadata ->> 'mimetype', ''), ';', 1));
  v_storlek := coalesce((o.metadata ->> 'size')::bigint, 0);
  if v_typ is null or v_typ not in ('txt', 'md', 'pdf', 'docx') then
    raise exception 'zeus_spärr: bara txt, md, pdf och docx';
  end if;
  v_vantad := case v_typ when 'txt' then 'text/plain' when 'md' then 'text/markdown'
                         when 'pdf' then 'application/pdf'
                         else 'application/vnd.openxmlformats-officedocument.wordprocessingml.document' end;
  if v_mime <> v_vantad and not (v_typ = 'md' and v_mime = 'text/plain') then
    raise exception 'zeus_spärr: filtypen stämmer inte med filändelsen';
  end if;
  if v_storlek < 1 or v_storlek > 10485760 then
    raise exception 'zeus_spärr: filen ska vara 1 byte till 10 MB';
  end if;
  -- 388: en uppladdning åt gången per arbetsyta, så att två samtidiga med samma innehåll inte båda blir nya.
  perform pg_advisory_xact_lock(hashtextextended(v_ws::text || ':zeus_ide_underlag_388', 0));
  if exists (select 1 from zeus_ide_underlag where sokvag = p_sokvag) then
    raise exception 'zeus_spärr: filen är redan lämnad';
  end if;
  -- 388: samma ägare och samma innehåll (zeus_ide_underlag_lika_388) ger det befintliga underlaget tillbaka.
  select * into v_samma from zeus_ide_underlag where id = zeus_ide_underlag_lika_388(p_sokvag);
  if found then
    return jsonb_build_object('underlag_id', v_samma.id, 'task_id', v_samma.task_id, 'status', v_samma.status,
                              'aterbrukad', true, 'sokvag', v_samma.sokvag);
  end if;
  if (select count(*) from zeus_ide_underlag where created_at > now() - interval '24 hours') >= per_dygn then
    raise exception 'zeus_spärr: dygnets tak för underlag (%) är nått (ide.underlag_per_dygn)', per_dygn;
  end if;
  perform set_config('zeus.ideunderlag_fn', '1', true);
  insert into zeus_ide_underlag (workspace_id, sokvag, filnamn, typ, storlek, anteckning, begaran_id)
  values (v_ws, p_sokvag, v_filnamn, v_typ, v_storlek, nullif(btrim(p_anteckning), ''), v_begaran)
  returning id into v_id;
  insert into agent_tasks (goal, workspace_id, source)
  values ('[TEXTLÄGE] [IDÉUNDERLAG] ' || v_id || ' Tobias har lämnat ett underlag för en egen affärsidé. '
          || 'Underlaget står efter målet. Fyll idékortet och lämna in det med idea_submit. Ta varje fält ur underlaget '
          || 'eller ur egen sökning på webben; hitta aldrig på efterfrågan, kunder eller siffror. Efterfrågan tar bara upp '
          || 'källor som du faktiskt har sett, med url; finns inga lämnas efterfragan som en tom lista, och Zeus märker den '
          || 'som inte belagd (ägarbeslut 2026-11-28: bevis krävs inte före bygget). Fält som underlaget inte ger fyller du '
          || 'med ditt eget utkast som börjar med ANTAGANDE (Zeus):. Anropa idea_incomplete bara om titel eller problem '
          || 'inte går att utläsa. Inget byggs, publiceras eller skickas.',
          v_ws, 'ide_underlag')
  returning id into v_task;
  update zeus_ide_underlag set task_id = v_task where id = v_id;
  perform set_config('zeus.ideunderlag_fn', '', true);
  return jsonb_build_object('underlag_id', v_id, 'task_id', v_task, 'status', 'vantar');
end $$;

-- ================================================================ 2. anropet med begärande-ID
-- Security invoker: inställningen gäller bara transaktionen och läses av (1), som prövar ägaren och allt annat.
create or replace function public.zeus_ide_underlag_skicka(p_sokvag text, p_anteckning text, p_begaran_id uuid)
returns jsonb language plpgsql security invoker set search_path = public, pg_temp as $$
declare
  r jsonb;
begin
  perform set_config('zeus.ide_underlag_begaran', coalesce(p_begaran_id::text, ''), true);
  r := public.zeus_ide_underlag_skicka(p_sokvag, p_anteckning);
  perform set_config('zeus.ide_underlag_begaran', '', true);
  return r;
end $$;
revoke all on function public.zeus_ide_underlag_skicka(text,text,uuid) from public, anon, authenticated, service_role;
grant execute on function public.zeus_ide_underlag_skicka(text,text,uuid) to authenticated;

-- ================================================================ 3. projektbygget klart när planens kvitton är klara (B15)
create function public.zeus_projektbygge_klar_388(p_order uuid)
returns boolean language plpgsql security definer set search_path = public, pg_temp as $$
declare
  k zeus_projekt_leveranskvitton;
  pl zeus_byggplaner;
  b zeus_projektbyggen;
  v_delar int;
  v_klara int;
  v_sha text;
  v_klar_at timestamptz;
  v_flagga text := coalesce(current_setting('zeus.projekt_fn', true), '');
begin
  select * into k from zeus_projekt_leveranskvitton where order_id = p_order and status = 'klar';
  if not found then
    return false;
  end if;
  -- Den aktiva planen: projektets senaste version som är godkänd eller klar. Kvittot ska höra till den.
  select x.* into pl from zeus_byggplaner x
   where x.project_id = k.project_id and x.status in ('godkand', 'klar')
   order by x.version desc limit 1;
  if pl.id is null or pl.id is distinct from (select o.plan_id from zeus_byggorder o where o.id = p_order) then
    return false;
  end if;
  v_delar := case when jsonb_typeof(pl.delar) = 'array' then jsonb_array_length(pl.delar) else 0 end;
  select count(distinct o.del_nr) into v_klara
    from zeus_byggorder o join zeus_projekt_leveranskvitton q on q.order_id = o.id
   where o.plan_id = pl.id and q.status = 'klar' and o.del_nr between 1 and v_delar;
  if v_delar < 1 or v_klara < v_delar then
    return false;
  end if;
  select q.mergad_sha, q.klar_at into v_sha, v_klar_at
    from zeus_byggorder o join zeus_projekt_leveranskvitton q on q.order_id = o.id
   where o.plan_id = pl.id and q.status = 'klar' and o.del_nr between 1 and v_delar
   order by q.klar_at desc, o.del_nr desc limit 1;
  select * into b from zeus_projektbyggen where project_id = k.project_id for update;
  if not found or (b.status = 'klar' and b.klar_at is not null and b.klar_at >= v_klar_at) then
    return false;
  end if;
  perform set_config('zeus.projekt_fn', '1', true);
  update zeus_projektbyggen
     set status = 'klar', senaste_commit = v_sha, klar_at = v_klar_at,
         sammanfattning = coalesce(sammanfattning, left('Leveranskvitton klara för alla ' || v_delar || ' delar i byggplan v'
                                                        || pl.version || ' (388); sista merge-commit ' || v_sha || '.', 2000))
   where project_id = k.project_id;
  perform set_config('zeus.projekt_fn', v_flagga, true);
  insert into agent_events (event_type, data)
  values ('projektbygge_klar', jsonb_build_object('project_id', k.project_id, 'plan_id', pl.id, 'version', pl.version,
                                                  'delar', v_delar, 'mergad_sha', v_sha, 'order_id', p_order,
                                                  'migration', '388'));
  return true;
end $$;

create function public.zeus_projektbygge_klar_388_trigger()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if new.status <> 'klar' or (tg_op = 'UPDATE' and old.status = 'klar') then
    return null;
  end if;
  begin
    perform zeus_projektbygge_klar_388(new.order_id);
  exception when others then
    insert into agent_events (event_type, data)
    values ('projektbygge388_fel', jsonb_build_object('order_id', new.order_id, 'project_id', new.project_id,
                                                      'kod', sqlstate, 'fel', left(sqlerrm, 300)));
  end;
  return null;
end $$;

create trigger zeus_projektbygge_klar_388 after insert or update of status on public.zeus_projekt_leveranskvitton
  for each row execute function public.zeus_projektbygge_klar_388_trigger();

revoke all on function public.zeus_projektbygge_klar_388(uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projektbygge_klar_388_trigger() from public, anon, authenticated, service_role;

-- ================================================================ 4. steget till Bygge (B10)
-- 230:s funktion och värde (Tobias 2026-11-27: "Zeus sköter steget till bygge."). Lansering och uppåt är klass B.
create or replace function zeus_steg_auto_max()
returns int language sql immutable set search_path = '' as $$ select 2 $$;

-- 357:s självtester prövade valet 2026-11-25 (Bygge är en fråga). Exakta textersättningar, som 367: ägare, ACL, säkerhet,
-- volatilitet och search_path står kvar; md5(prosrc) prövas före och efter.
do $andra388$
declare
  r record;
  v_def text;
  v_agare oid;
  v_acl text;
  v_sec boolean;
  v_vol "char";
  v_cfg text[];
  i int;
  n int;
begin
  for r in select * from (values
    ('public.zeus_selftest_nasta_steg_230()', 'dc71c8c17eac7c07079d1cdc8abda690', '941d49cacae9f1c89c01ddeda4b28f6a',
     array[$g$      -- 357 (Tobias 2026-11-25, "Zeus höjer till Validering"): Validering -> Bygge kräver ägarens ja. Både via svepet med tom
      -- jwt och som service_role blir steget en fråga i beslutskön, och fasen står kvar i Validering.$g$, $g$        if (select phase from board_projects where id = q) <> 'Validering'
           or exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id = q and till = 'Bygge') then
          msg := 'Validering -> Bygge skedde utan ägarens ja ' || case when i = 1 then 'via svepet med tom jwt' else 'som service_role' end
                 || ': ' || (select phase from board_projects where id = q);
        elsif not exists (select 1 from zeus_agarbeslut a join zeus_steg_begaran s on s.agarbeslut_id = a.id
                           where s.project_id = q and s.till_steg = 2 and a.status = 'vantar' and a.fragat_av = 'fasgrind') then
          msg := 'Validering -> Bygge gav ingen fråga ' || case when i = 1 then 'via svepet med tom jwt' else 'som service_role' end;$g$, $g$    test := '5. fasgrinden: Idé till Validering sker själv, loggas och kan ångras; Validering till Bygge (357) och Lansering ger en fråga, Lansering igen först efter sju dagar';$g$],
     array[$n$      -- 388 (Tobias 2026-11-27, "Zeus sköter steget till bygge."): Validering -> Bygge höjer Zeus själv. Både via svepet
      -- med tom jwt och som service_role blir fasen Bygge, loggad i zeus_sjalvandring, utan fråga i beslutskön.$n$, $n$        if (select phase from board_projects where id = q) <> 'Bygge'
           or not exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id = q and fran = 'Validering' and till = 'Bygge') then
          msg := 'Zeus höjde inte Validering -> Bygge själv (388) ' || case when i = 1 then 'via svepet med tom jwt' else 'som service_role' end
                 || ': ' || (select phase from board_projects where id = q);
        elsif exists (select 1 from zeus_agarbeslut where project_id = q) or exists (select 1 from zeus_steg_begaran where project_id = q) then
          msg := 'Validering -> Bygge frågade ägaren (388) ' || case when i = 1 then 'via svepet med tom jwt' else 'som service_role' end;$n$, $n$    test := '5. fasgrinden: Idé till Validering sker själv, loggas och kan ångras; Validering till Bygge sker själv (388) och Lansering ger en fråga, Lansering igen först efter sju dagar';$n$]),
    ('public.zeus_selftest_beteende_262()', '50dfc26ad3aa41f68f3867770dd4714f', '7e4298251107c0658dfd6fd57416df7d',
     array[$g$    -- 5. Svepet höjer Idé -> Validering av sig själv, loggat och utan fråga, och 357 tog bort kraven på plan och efterfrågebevis:
    --    projektet utan plan höjs också. Validering -> Bygge är en fråga till ägaren (357, Tobias 2026-11-25) och höjs efter
    --    ja utan efterfrågebevis.$g$, $g$        if zeus_steg_auto_max() <> 1 then
          msg2 := 'zeus_steg_auto_max är ' || zeus_steg_auto_max() || ', inte 1 (Validering)';
        elsif r ->> 'status' <> 'fraga' or (select phase from board_projects where id = p) <> 'Validering' then
          msg2 := 'Validering -> Bygge blev ingen fråga till ägaren (357): ' || r::text;
        elsif exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id = p and till = 'Bygge') then
          msg2 := 'Bygge loggades som ett automatiskt fassteg';
        else
          perform set_config('request.jwt.claims', owner_claims, true);
          perform zeus_agarbeslut_svara((r ->> 'beslut_id')::uuid, 'ja', null);
          r := zeus_steg_verkstall((r ->> 'begaran_id')::uuid);
          perform set_config('request.jwt.claims', '', true);
          if r ->> 'status' <> 'verkstalld' or (select phase from board_projects where id = p) <> 'Bygge' then
            msg2 := 'ägarens ja höjde inte Validering -> Bygge utan efterfrågebevis (357): ' || r::text;
          end if;
        end if;$g$, $g$      if zeus_steg_auto_max() <> 1 then  -- 357: Tobias 2026-11-25
        msg3 := 'zeus_steg_auto_max är ' || zeus_steg_auto_max() || ', inte 1 (Validering)';$g$, $g$  test := '5. svepet höjer Idé -> Validering av sig själv (loggat, utan fråga); Validering -> Bygge är en fråga och höjs efter ägarens ja utan efterfrågebevis (357)';$g$],
     array[$n$    -- 5. Svepet höjer Idé -> Validering av sig själv, loggat och utan fråga, och 357 tog bort kraven på plan och efterfrågebevis:
    --    projektet utan plan höjs också. Validering -> Bygge höjer Zeus själv, loggat och utan fråga (388, Tobias
    --    2026-11-27: "Zeus sköter steget till bygge.").$n$, $n$        if zeus_steg_auto_max() <> 2 then
          msg2 := 'zeus_steg_auto_max är ' || zeus_steg_auto_max() || ', inte 2 (Bygge)';
        elsif r ->> 'status' <> 'hojd' or (select phase from board_projects where id = p) <> 'Bygge' then
          msg2 := 'Zeus höjde inte Validering -> Bygge själv (388): ' || r::text;
        elsif not exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id = p and fran = 'Validering' and till = 'Bygge') then
          msg2 := 'Bygge loggades inte som Zeus självändring (388)';
        elsif exists (select 1 from zeus_agarbeslut where project_id = p and fragat_av = 'fasgrind')
              or exists (select 1 from zeus_steg_begaran where project_id = p) then
          msg2 := 'Validering -> Bygge frågade ägaren (388)';
        end if;$n$, $n$      if zeus_steg_auto_max() <> 2 then  -- 388: Tobias 2026-11-27
        msg3 := 'zeus_steg_auto_max är ' || zeus_steg_auto_max() || ', inte 2 (Bygge)';$n$, $n$  test := '5. svepet höjer Idé -> Validering av sig själv (loggat, utan fråga); Validering -> Bygge höjer Zeus själv, loggat och utan fråga (388)';$n$]),
    ('public.zeus_selftest_fasgrind_357()', 'b85b98d47c80000bbd2a6b5cfd6b4eaf', 'c5cd8ec892a5e406af0afa7065facf4e',
     array[$g$  -- 8. Zeus höjer själv bara Idé -> Validering (Tobias 2026-11-25, "Zeus höjer till Validering"): svepet höjer Idé -> Validering
  --    (loggat, utan fråga) men inte Validering -> Bygge; Bygge blir en fråga i beslutskön och höjs först efter ägarens ja.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    insert into board_projects (name, thesis, status, phase) values ('Självtest 357 idé', 'Prov för steghöjningen.', 'aktiv', 'Idé')
      returning id into p;
    insert into board_projects (name, thesis, status, phase) values ('Självtest 357 validering', 'Prov för steghöjningen.', 'aktiv', 'Validering')
      returning id into q;
    if zeus_steg_auto_max() <> 1 then
      msg := 'zeus_steg_auto_max är ' || zeus_steg_auto_max() || ', inte 1 (Validering)';
    end if;
    if msg is null then
      perform zeus_fasgrind_svep();
      if (select phase from board_projects where id = p) <> 'Validering'
         or not exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id = p and fran = 'Idé' and till = 'Validering') then
        msg := 'svepet höjde inte Idé -> Validering av sig själv: ' || (select phase from board_projects where id = p);
      elsif exists (select 1 from zeus_agarbeslut where project_id = p) then
        msg := 'Idé -> Validering frågade ägaren';
      elsif (select phase from board_projects where id = q) <> 'Validering'
            or exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id = q) then
        msg := 'svepet höjde Validering -> Bygge utan ägarens ja: ' || (select phase from board_projects where id = q);
      elsif not exists (select 1 from zeus_steg_begaran s join zeus_agarbeslut a on a.id = s.agarbeslut_id
                          where s.project_id = q and s.till_steg = 2 and a.status = 'vantar' and a.fragat_av = 'fasgrind') then
        msg := 'Validering -> Bygge blev ingen fråga i beslutskön';
      end if;
    end if;
    -- Ett andra svep: projektet som nyss blev Validering höjs inte vidare, och frågan om Bygge ställs inte två gånger.
    if msg is null then
      perform zeus_fasgrind_svep();
      if (select phase from board_projects where id = p) <> 'Validering' then
        msg := 'andra svepet höjde Validering -> Bygge';
      elsif (select count(*) from zeus_steg_begaran where project_id = q) <> 1 then
        msg := 'frågan om Bygge ställdes två gånger';
      end if;
    end if;
    -- Efter ägarens ja och Höj steget: Bygge.
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      select s.id, s.agarbeslut_id into beg, bes from zeus_steg_begaran s where s.project_id = q;
      perform zeus_agarbeslut_svara(bes, 'ja', null);
      r := zeus_steg_verkstall(beg);
      if r ->> 'status' <> 'verkstalld' or (select phase from board_projects where id = q) <> 'Bygge' then
        msg := 'ägarens ja höjde inte Validering -> Bygge: ' || r::text;
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '8. svepet höjer Idé -> Validering av sig själv men inte Validering -> Bygge; Bygge blir en fråga och höjs efter ägarens ja (zeus_steg_auto_max = 1)';$g$],
     array[$n$  -- 8. Zeus höjer själv Idé -> Validering och Validering -> Bygge (388, Tobias 2026-11-27: "Zeus sköter steget till bygge.",
  --    som ersätter valet 2026-11-25): svepet höjer båda stegen loggat och utan fråga; Lansering höjs aldrig av svepet.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    insert into board_projects (name, thesis, status, phase) values ('Självtest 357 idé', 'Prov för steghöjningen.', 'aktiv', 'Idé')
      returning id into p;
    insert into board_projects (name, thesis, status, phase) values ('Självtest 357 validering', 'Prov för steghöjningen.', 'aktiv', 'Validering')
      returning id into q;
    if zeus_steg_auto_max() <> 2 then
      msg := 'zeus_steg_auto_max är ' || zeus_steg_auto_max() || ', inte 2 (Bygge)';
    end if;
    if msg is null then
      perform zeus_fasgrind_svep();
      if (select phase from board_projects where id = p) <> 'Validering'
         or not exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id = p and fran = 'Idé' and till = 'Validering') then
        msg := 'svepet höjde inte Idé -> Validering av sig själv: ' || (select phase from board_projects where id = p);
      elsif (select phase from board_projects where id = q) <> 'Bygge'
            or not exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id = q and fran = 'Validering' and till = 'Bygge') then
        msg := 'svepet höjde inte Validering -> Bygge av sig själv (388): ' || (select phase from board_projects where id = q);
      elsif exists (select 1 from zeus_agarbeslut where project_id in (p, q))
            or exists (select 1 from zeus_steg_begaran where project_id in (p, q)) then
        msg := 'ett automatiskt steg frågade ägaren';
      end if;
    end if;
    -- Ett andra svep: projektet som nyss blev Validering höjs till Bygge; projektet i Bygge går inte vidare (grinden till
    -- Lansering kräver en klar byggplan, och Lansering är alltid en fråga).
    if msg is null then
      perform zeus_fasgrind_svep();
      if (select phase from board_projects where id = p) <> 'Bygge' then
        msg := 'andra svepet höjde inte Validering -> Bygge: ' || (select phase from board_projects where id = p);
      elsif (select phase from board_projects where id = q) <> 'Bygge'
            or exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id in (p, q) and till = 'Lansering') then
        msg := 'svepet höjde Bygge -> Lansering';
      elsif exists (select 1 from zeus_agarbeslut where project_id in (p, q))
            or exists (select 1 from zeus_steg_begaran where project_id in (p, q)) then
        msg := 'svepet frågade ägaren om ett steg till Bygge';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '8. svepet höjer Idé -> Validering och Validering -> Bygge av sig själv, loggat och utan fråga (388, ägarbeslut 2026-11-27); Lansering höjs inte av svepet';$n$]),
    ('public.zeus_beteende_fas_fast(uuid[],timestamptz)', 'a105eaa4a0fe6a706a5935e507471cfa', '38dcdff87c9688eeeb1a36b1d5cf022c',
     array[$g$             and not zeus_ar_egen_cell(bp.id) and not zeus_projekt_pausar(bp.id)$g$],
     array[$n$             and not zeus_ar_egen_cell(bp.id) and not zeus_projekt_pausar(bp.id)
             -- 388: bara ett projekt vars grind är grön och som inte väntar på ägaren (öppen begäran) står still av ett fel i
             -- Zeus; ett rött krav (till exempel rökprovets sandlåda) eller en obesvarad fråga är inget incidentärende.
             and coalesce((select c.grind_gron and coalesce(c.begaran_status, '') not in ('vantar', 'ja')
                             from zeus_cell_styrning c where c.project_id = bp.id), false)$n$])
  ) x(sig, fore, efter, gammal, ny) loop
    if (select md5(prosrc) from pg_proc where oid = to_regprocedure(r.sig)) is distinct from r.fore then
      raise exception '388: oväntad källa för %', r.sig;
    end if;
    v_def := pg_get_functiondef(to_regprocedure(r.sig));
    for i in 1 .. cardinality(r.gammal) loop
      n := (length(v_def) - length(replace(v_def, r.gammal[i], ''))) / length(r.gammal[i]);
      if n <> 1 then
        raise exception '388: text % att ersätta finns % gånger i %', i, n, r.sig;
      end if;
      v_def := replace(v_def, r.gammal[i], r.ny[i]);
    end loop;
    select p.proowner, coalesce(p.proacl::text, ''), p.prosecdef, p.provolatile, p.proconfig
      into v_agare, v_acl, v_sec, v_vol, v_cfg from pg_proc p where p.oid = to_regprocedure(r.sig);
    execute v_def;
    if (select md5(prosrc) from pg_proc where oid = to_regprocedure(r.sig)) is distinct from r.efter then
      raise exception '388: % fick inte väntad källa (md5 %)', r.sig,
        (select md5(prosrc) from pg_proc where oid = to_regprocedure(r.sig));
    end if;
    if exists (select 1 from pg_proc p where p.oid = to_regprocedure(r.sig)
                 and (p.proowner <> v_agare or coalesce(p.proacl::text, '') <> v_acl or p.prosecdef <> v_sec
                      or p.provolatile <> v_vol or p.proconfig is distinct from v_cfg)) then
      raise exception '388: % ändrade ägare, rättigheter, säkerhet, volatilitet eller search_path', r.sig;
    end if;
  end loop;
end
$andra388$;

-- ================================================================ självtestet
-- Läser det installerade schemat och de rena funktionerna. Beteendet prövas i tests/db/g0_388.sql.
create function public.zeus_selftest_g0_388()
returns table(test text, ok boolean, detalj text)
language sql stable set search_path = public, pg_temp as $$
  select 'Innehållsnyckel', zeus_ide_underlag_innehall_388('{"eTag": "\"F2CEEBA106E13B97C8D58A944AB8A09E\"", "size": 100}')
           = 'f2ceeba106e13b97c8d58a944ab8a09e:100'
           and zeus_ide_underlag_innehall_388('{"size": 100}') is null
           and zeus_ide_underlag_innehall_388('{"eTag": "\"x\"", "size": 100}') is null
           and zeus_ide_underlag_fonster_388() = interval '10 minutes',
         'Samma innehåll är lagringens eTag och storlek; utan eTag ingen nyckel; fönstret är tio minuter'
  union all
  select 'Intaget', position('zeus_ide_underlag_lika_388(p_sokvag)' in p.prosrc) > position('filen är redan lämnad' in p.prosrc)
           and position('zeus_ide_underlag_lika_388(p_sokvag)' in p.prosrc) < position('dygnets tak för underlag' in p.prosrc)
           and position('begaran_id = v_begaran' in p.prosrc) < position('nödstoppet är på' in p.prosrc)
           and p.prosrc like '%''aterbrukad'', true%'
           and p.prosrc like '%insert into zeus_ide_underlag (workspace_id, sokvag, filnamn, typ, storlek, anteckning, begaran_id)%'
           and p.prosrc like '%Anropa idea_incomplete bara om titel eller problem%'
           and p.prosrc like '%if not public.is_admin() then%',
         'Samma begärande-ID, eller samma ägare och innehåll, ger samma underlag före taket; 385:s mål och kontroller står kvar'
    from pg_proc p where p.oid = to_regprocedure('public.zeus_ide_underlag_skicka(text,text)')
  union all
  select 'Begärande-ID', not p.prosecdef and p.prosrc like '%zeus.ide_underlag_begaran%'
           and exists (select 1 from pg_indexes where indexname = 'zeus_ide_underlag_begaran_388'),
         'Anropet med begärande-ID är security invoker och använder samma funktion; ID:t är unikt'
    from pg_proc p where p.oid = to_regprocedure('public.zeus_ide_underlag_skicka(text,text,uuid)')
  union all
  select 'Projektbygget', exists (select 1 from pg_trigger t where t.tgrelid = 'public.zeus_projekt_leveranskvitton'::regclass
                                    and t.tgname = 'zeus_projektbygge_klar_388' and t.tgenabled = 'O'
                                    and t.tgfoid = 'public.zeus_projektbygge_klar_388_trigger()'::regprocedure),
         'Ett klart leveranskvitto prövar om projektets aktiva plan är levererad och sätter då projektbygget till klar'
  union all
  select 'Steget till Bygge', zeus_steg_auto_max() = 2
           and (select md5(prosrc) from pg_proc where oid = to_regprocedure('public.zeus_steg_auto(uuid)')) = '60d56c9845ad99ce8b076c0b51343608',
         'Zeus höjer själv till Bygge (ägarbeslut 2026-11-27); Lansering och uppåt är en fråga som förut (zeus_steg_auto oförändrad)'
  union all
  select 'Självtesterna', (select md5(prosrc) from pg_proc where oid = to_regprocedure('public.zeus_selftest_nasta_steg_230()')) = '941d49cacae9f1c89c01ddeda4b28f6a'
           and (select md5(prosrc) from pg_proc where oid = to_regprocedure('public.zeus_selftest_beteende_262()')) = '7e4298251107c0658dfd6fd57416df7d'
           and (select md5(prosrc) from pg_proc where oid = to_regprocedure('public.zeus_selftest_fasgrind_357()')) = 'c5cd8ec892a5e406af0afa7065facf4e'
           and (select md5(prosrc) from pg_proc where oid = to_regprocedure('public.zeus_beteende_fas_fast(uuid[],timestamptz)')) = '38dcdff87c9688eeeb1a36b1d5cf022c',
         '230:s, 262:s och 357:s självtester prövar ägarbeslutet 2026-11-27; fas_fast räknar bara gröna grindar utan öppen begäran'
  union all
  select 'Rättigheter', not exists (
    select 1 from unnest(array['zeus_ide_underlag_fonster_388()', 'zeus_ide_underlag_innehall_388(jsonb)',
                               'zeus_ide_underlag_lika_388(text)', 'zeus_projektbygge_klar_388(uuid)',
                               'zeus_projektbygge_klar_388_trigger()', 'zeus_selftest_g0_388()']) f
     cross join unnest(array['anon', 'authenticated', 'service_role']) r
     where has_function_privilege(r, to_regprocedure('public.' || f), 'execute'))
           and has_function_privilege('authenticated', 'public.zeus_ide_underlag_skicka(text,text)', 'execute')
           and has_function_privilege('authenticated', 'public.zeus_ide_underlag_skicka(text,text,uuid)', 'execute')
           and not has_function_privilege('anon', 'public.zeus_ide_underlag_skicka(text,text,uuid)', 'execute')
           and not has_function_privilege('service_role', 'public.zeus_ide_underlag_skicka(text,text,uuid)', 'execute')
           and not has_function_privilege('anon', 'public.zeus_ide_underlag_skicka(text,text)', 'execute'),
         'Bara ägarens roll anropar intaget; inga API-roller kör 388:s hjälpfunktioner'
$$;
revoke all on function public.zeus_selftest_g0_388() from public, anon, authenticated, service_role;
