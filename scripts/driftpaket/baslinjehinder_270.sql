-- Rollbackbundet driftprov för 270 (baslinjehinder i beslutskön). Filen ingår aldrig i
-- installationen; torrkörningen rullar tillbaka allt. Detta är den granskade adaptern för
-- tests/db/baslinjehinder_270.sql: CI-fixturens `set local session authorization` ersätts
-- av en dubbel av zeus_agarens_session() inne i en subtransaktion som alltid rullas tillbaka
-- (samma mönster som 699). Den riktiga spärren prövas negativt utan dubbel: riktiga
-- ägar-claims i direkt-SQL räcker inte, eftersom session_user inte är authenticator.
create function public.zeus_drift_baslinjehinder_probe_270()
returns table(test text, ok boolean) language plpgsql security invoker set search_path=public as $probe$
declare
  ws uuid; p uuid; p_nej uuid; p_gen uuid; p_paus uuid; p_fel uuid; p_ok uuid;
  b uuid; b_nej uuid; b_gen uuid; b_paus uuid; fel text; def text;
begin
  begin
    perform set_config('zeus.moln_dispatch_av','1',true);
    perform set_config('request.jwt.claims','',true);
    select id into ws from zeus_workspaces where slug='projekt';

    insert into board_projects(name,thesis,status,workspace_id)
      values('Driftprov 270','Rollbackbunden kontroll av baslinjehindret','aktiv',ws) returning id into p;
    perform set_config('zeus.forstaelse_fn','1',true);
    insert into zeus_projekt_forstaelse(project_id,kalla) values(p,'migration');
    insert into zeus_projekt_underlag_ko(project_id,behovs,omgang,begaran) values(p,false,1,1);
    perform set_config('zeus.forstaelse_fn','',true);

    test := '270: ingen fråga före avslutat analysförsök';
    ok := zeus_baslinjehinder_fraga_270(p) is null;
    return next;

    perform set_config('zeus.forstaelse_fn','1',true);
    insert into agent_tasks(goal,workspace_id,status,error)
      values('[TEXTLÄGE] [PROJEKTANALYS ' || p || '] omgång 1 mall 1 driftprov',ws,'cancelled','max_tokens');
    perform set_config('zeus.forstaelse_fn','',true);
    b := zeus_baslinjehinder_fraga_270(p);
    test := '270: saknad rapport ger exakt en fråga, idempotent';
    ok := b is not null and zeus_baslinjehinder_fraga_270(p) = b;
    return next;

    test := '270: frågan syns i beslutskön med rätt rekommendation';
    ok := exists(select 1 from zeus_beslutsko where id=b and project_id=p)
      and exists(select 1 from zeus_agarbeslut where id=b and rekommendation like 'Beställ en ny baslinje%');
    return next;

    test := '270: ingen läsning beställd utan ägar-ja';
    ok := not (select behovs from zeus_projekt_underlag_ko where project_id=p)
      and not zeus_projekt_baslinje_godkand(p);
    return next;

    -- Den riktiga spärren: äkta claims i direkt-SQL, men session_user är inte authenticator.
    perform set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}',true);
    begin
      perform zeus_agarbeslut_svara(b,'ja',null);
      fel := '';
    exception when others then
      fel := sqlerrm;
    end;
    test := '270: ägarspärren nekar svar utan riktig ägarsession';
    ok := fel like '%bara ägaren%';
    return next;

    -- Dubbel av sessionsankaret, bara för de positiva svaren. Subtransaktionens
    -- rollback (ZP270 nedan) tar bort dubbeln; inget består efter provet.
    execute $ddl$create or replace function public.zeus_agarens_session()
      returns boolean language sql stable set search_path=public as $f$ select true $f$$ddl$;

    perform zeus_agarbeslut_svara(b,'ja',null);
    test := '270: ja beställer exakt en ny läsning med kvitto';
    ok := exists(select 1 from zeus_projekt_underlag_ko q where q.project_id=p and q.behovs and q.begaran=2)
      and exists(select 1 from zeus_agarbeslut where id=b and status='verkstalld'
                 and resultat like 'Ny baslinje beställd%');
    return next;

    test := '270: ja kringgår inte Proceed';
    ok := not zeus_projekt_baslinje_godkand(p)
      and not exists(select 1 from zeus_malprofil where project_id=p and status='gallande');
    return next;

    test := '270: ingen ny fråga medan läsningen är beställd';
    ok := zeus_baslinjehinder_fraga_270(p) is null;
    return next;

    -- nej-flödet: eget projekt och egen generation.
    insert into board_projects(name,thesis,status,workspace_id)
      values('Driftprov 270 nej','Rollbackbunden kontroll av baslinjehindret','aktiv',ws) returning id into p_nej;
    perform set_config('zeus.forstaelse_fn','1',true);
    insert into zeus_projekt_forstaelse(project_id,kalla) values(p_nej,'migration');
    insert into zeus_projekt_underlag_ko(project_id,behovs,omgang,begaran) values(p_nej,false,2,2);
    insert into agent_tasks(goal,workspace_id,status,error)
      values('[TEXTLÄGE] [PROJEKTANALYS ' || p_nej || '] omgång 2 mall 1 driftprov',ws,'cancelled','max_tokens');
    perform set_config('zeus.forstaelse_fn','',true);
    b_nej := zeus_baslinjehinder_fraga_270(p_nej);
    perform zeus_agarbeslut_svara(b_nej,'nej','Behåll stoppet');
    test := '270: nej verkställs med sparat ägarsvar och slutkvitto';
    ok := exists(select 1 from zeus_agarbeslut where id=b_nej and status='verkstalld'
                 and kommentar='Behåll stoppet' and verkstalld_at is not null
                 and resultat='Ingen ny läsning beställs. Projektets baslinjegrind och stopp står kvar.')
      and not (select behovs from zeus_projekt_underlag_ko where project_id=p_nej);
    return next;

    test := '270: nej återskapar inte frågan i samma generation';
    ok := zeus_baslinjehinder_fraga_270(p_nej) = b_nej
      and not exists(select 1 from zeus_beslutsko where project_id=p_nej)
      and (select count(*) from zeus_agarbeslut where project_id=p_nej) = 1;
    return next;

    -- Överspelad generation: köposten har gått vidare, den gamla frågan ska lämna kön.
    insert into board_projects(name,thesis,status,workspace_id)
      values('Driftprov 270 generation','Rollbackbunden kontroll av baslinjehindret','aktiv',ws) returning id into p_gen;
    perform set_config('zeus.forstaelse_fn','1',true);
    insert into zeus_projekt_forstaelse(project_id,kalla) values(p_gen,'migration');
    insert into zeus_projekt_underlag_ko(project_id,behovs,omgang,begaran) values(p_gen,false,2,2);
    insert into agent_tasks(goal,workspace_id,status,error)
      values('[TEXTLÄGE] [PROJEKTANALYS ' || p_gen || '] omgång 2 mall 1 driftprov',ws,'cancelled','max_tokens');
    perform set_config('zeus.forstaelse_fn','',true);
    b_gen := zeus_baslinjehinder_fraga_270(p_gen);
    perform set_config('zeus.forstaelse_fn','1',true);
    update zeus_projekt_underlag_ko set begaran=3,behovs=true where project_id=p_gen;
    perform set_config('zeus.forstaelse_fn','',true);
    test := '270: överspelad generation inaktiveras utan ny fråga';
    ok := zeus_baslinjehinder_fraga_270(p_gen) is null
      and exists(select 1 from zeus_agarbeslut where id=b_gen and status='inaktuell')
      and not exists(select 1 from zeus_beslutsko where id=b_gen);
    return next;

    -- Pausat projekt: ägarsvaret nekas av projektspärren.
    insert into board_projects(name,thesis,status,workspace_id)
      values('Driftprov 270 paus','Rollbackbunden kontroll av baslinjehindret','aktiv',ws) returning id into p_paus;
    perform set_config('zeus.forstaelse_fn','1',true);
    insert into zeus_projekt_forstaelse(project_id,kalla) values(p_paus,'migration');
    insert into zeus_projekt_underlag_ko(project_id,behovs,omgang,begaran) values(p_paus,false,1,1);
    insert into agent_tasks(goal,workspace_id,status,error)
      values('[TEXTLÄGE] [PROJEKTANALYS ' || p_paus || '] omgång 1 mall 1 driftprov',ws,'cancelled','max_tokens');
    perform set_config('zeus.forstaelse_fn','',true);
    b_paus := zeus_baslinjehinder_fraga_270(p_paus);
    update board_projects set phase='Pausat' where id=p_paus;
    begin
      perform zeus_agarbeslut_svara(b_paus,'ja',null);
      fel := '';
    exception when others then
      fel := sqlerrm;
    end;
    test := '270: pausat projekt nekas ägarsvar';
    ok := fel like '%projektet är inte aktivt%';
    return next;

    -- Felisolering: ett trasigt projekt får inte hindra nästa projekt i svepet.
    insert into board_projects(name,thesis,status,workspace_id)
      values('Driftprov 270 fel','Rollbackbunden kontroll av baslinjehindret','aktiv',ws) returning id into p_fel;
    insert into board_projects(name,thesis,status,workspace_id)
      values('Driftprov 270 isolerat','Rollbackbunden kontroll av baslinjehindret','aktiv',ws) returning id into p_ok;
    perform set_config('zeus.forstaelse_fn','1',true);
    insert into zeus_projekt_forstaelse(project_id,kalla) values(p_fel,'migration'),(p_ok,'migration');
    insert into zeus_projekt_underlag_ko(project_id,behovs,omgang,begaran) values(p_fel,false,1,1),(p_ok,false,1,1);
    insert into agent_tasks(goal,workspace_id,status,error)
      values('[TEXTLÄGE] [PROJEKTANALYS ' || p_fel || '] omgång 1 mall 1 driftprov',ws,'cancelled','max_tokens'),
            ('[TEXTLÄGE] [PROJEKTANALYS ' || p_ok || '] omgång 1 mall 1 driftprov',ws,'cancelled','max_tokens');
    perform set_config('zeus.forstaelse_fn','',true);
    create temporary table drift270_fel(projekt uuid);
    insert into drift270_fel values(p_fel);
    select pg_get_functiondef('zeus_baslinjehinder_fraga_270(uuid)'::regprocedure) into def;
    execute replace(def,'public.zeus_baslinjehinder_fraga_270(','pg_temp.riktig270(');
    execute $ddl$create or replace function public.zeus_baslinjehinder_fraga_270(p_projekt uuid)
      returns uuid language plpgsql security definer set search_path=public as $fn$
      begin
        if p_projekt=(select projekt from pg_temp.drift270_fel) then raise exception 'simulerad rådiagnostik'; end if;
        return pg_temp.riktig270(p_projekt);
      end $fn$$ddl$;
    perform zeus_baslinjehinder_svep_270();
    test := '270: ett projektfel stoppar inte svepet och kvitteras säkert';
    ok := exists(select 1 from zeus_beslutsko where project_id=p_ok)
      and exists(select 1 from agent_events x where x.event_type='baslinjehinder270_fel'
                 and x.data->>'project_id'=p_fel::text
                 and x.data->>'fel'='Baslinjefrågan kunde inte säkerställas.');
    return next;

    test := '270: interna funktioner är inte publika';
    ok := not has_function_privilege('authenticated','zeus_baslinjehinder_fraga_270(uuid)','execute')
      and not has_function_privilege('service_role','zeus_baslinjehinder_svep_270()','execute')
      and not has_function_privilege('authenticated','zeus_baslinjehinder_svar_270()','execute');
    return next;

    -- Returnerade rader överlever subtransaktionens rollback; varje fixtur och dubbel ogörs.
    raise exception using errcode='ZP270', message='rollback deployment fixtures';
  exception when sqlstate 'ZP270' then null;
  end;
end $probe$;
revoke all on function public.zeus_drift_baslinjehinder_probe_270() from public,anon,authenticated,service_role;

create function public.zeus_selftest_drift_baslinjehinder_270()
returns table(test text,ok boolean) language sql security invoker set search_path=public as $$
 select * from public.zeus_drift_baslinjehinder_probe_270()
$$;
revoke all on function public.zeus_selftest_drift_baslinjehinder_270() from public,anon,authenticated,service_role;
