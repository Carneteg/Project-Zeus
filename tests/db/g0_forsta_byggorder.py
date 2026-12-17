"""Samma G0-plan och dess första order i en nätlös kopia av 1232:s PostgreSQL-projekt."""
import json
from pathlib import Path
import re
import socket

from tests.db.g0_forsta_byggorder_git import prove_submission


OWNER = Path(__file__).with_name("leveranskvitto_376_driftlik.sql")
PROBE = "zeus_selftest_g0_med_produkttester_order"
RUN_ID = 123501


def owner_request(query):
    # Samma PostgREST-roller som i det just utförda G0-Proceed-provet.
    return ("begin;\nset local session authorization authenticator;\nset local role authenticated;\n"
            "select set_config('request.jwt.claims', :'agare', true) as satt \\gset\n" + query + "\ncommit;")


def approval(db, project, plan, owner):
    no_order = "select count(*) from public.zeus_byggorder where project_id=:'p'::uuid;"
    assert db.json(no_order, p=project) == 0
    answer = "select to_jsonb(public.zeus_agarbeslut_svara(:'q'::uuid,'ja','Simulerat planbeslut för G0.'));"
    outsider = owner | {"email": "utan-mandat@example.invalid",
                        "sub": "00000000-0000-4000-8000-000000000123"}
    result = db.execute(owner_request(answer), agare=outsider, q=plan["fraga"], allowed_failure=True)
    assert result.returncode and "ägaren" in result.stderr.decode(), result.stderr
    wrong = "select public.zeus_byggplan_godkann(:'plan'::uuid, repeat('0',64));"
    result = db.execute(owner_request(wrong), agare=owner, plan=plan["plan"], allowed_failure=True)
    assert result.returncode and "ändrats sedan" in result.stderr.decode(), result.stderr
    assert db.json(no_order, p=project) == 0
    assert db.json("select to_jsonb(status) from public.zeus_agarbeslut where id=:'q'::uuid;",
                   q=plan["fraga"]) == "vantar"
    db.execute(owner_request(answer), agare=owner, q=plan["fraga"])
    saved = db.json("""
select jsonb_build_object('status',p.status,'sha',p.sha256,'lasning',p.repo_lasning_id,'fraga',a.status,
                          'svar',a.svar,'antal',count(o.id),'ordrar',jsonb_agg(to_jsonb(o) order by o.del_nr))
from public.zeus_byggplaner p join public.zeus_agarbeslut a on a.byggplan_id=p.id
left join public.zeus_byggorder o on o.plan_id=p.id and o.project_id=p.project_id
where p.id=:'plan'::uuid and p.project_id=:'p'::uuid and a.id=:'q'::uuid
group by p.id,a.id;
""", plan=plan["plan"], p=project, q=plan["fraga"])
    assert (saved["status"],saved["sha"],saved["lasning"],saved["fraga"],saved["svar"],saved["antal"]) == (
        "godkand",plan["sha"],plan["repo_lasning_id"],"verkstalld","ja",1), saved
    order, = saved["ordrar"]
    stage = plan["del"]
    assert order["del_nr"] == stage["nr"] == 1 and order["forsok"] == 0
    assert order["status"] == "planerad" and order["sokvagar"] == stage["sokvagar"] == ["docs/specifikation.md"]
    assert order["project_id"] == project
    assert order["plan_id"] == plan["plan"] and order["klart_nar"] == stage["klart_nar"]
    assert db.json(no_order, p=project) == 1
    # Efter ny anslutning får en upprepad attest eller schemaläggning aldrig en ny order.
    result = db.execute(owner_request(answer), agare=owner, q=plan["fraga"], allowed_failure=True)
    assert result.returncode and ("redan" in result.stderr.decode() or "vänt" in result.stderr.decode()), result.stderr
    assert db.json("select to_jsonb(public.zeus_byggorder_nasta(:'p'::uuid));", p=project) is None
    assert db.json(no_order,p=project) == 1
    return order


def fixture_project_start(db, fixture):
    """Låt samma provprojekt passera 481 med riktig karta, kartbeslut och mätpunkt."""
    from tests.db.g0_orderkvitto_ny_baslinje import claim_control_task, complete_task

    project, worker = fixture["project"], fixture["worker"]
    task = db.json("""
select to_jsonb(id) from agent_tasks where source='systemkarta' and status='pending'
and zeus_systemkarta_projekt(id)=:'p'::uuid;
""", p=project)
    assert task, "Mandatets kartuppdrag saknas"
    claim_control_task(db, task, worker)
    mapping = {"sammanfattning": "Lokal vattensida med mätvärden för orten.",
               "komponenter": [{"id": "vattenvy", "namn": "Vattensida", "lager": "gransnitt",
                                 "status": "saknas", "utforande": "blockerat",
                                 "atgard": "Bygg och prova vattenstånd och badtemperatur i index.html."}],
               "kanter": []}
    saved = db.json("select zeus_systemkarta_spara(:'t'::uuid,:'k'::jsonb);", service=True, t=task, k=mapping)
    complete_task(db, task, worker, {"systemkarta_id": saved["systemkarta_id"]})
    db.execute("update board_projects set goal_target=5,goal_unit='besokare',goal_source='besok' where id=:'p'::uuid;",
               p=project)
    assert db.json("select to_jsonb(not karta and baslinje and matpunkt and not redan_i_drift) "
                   "from zeus_projektstart_481 where project_id=:'p'::uuid;", p=project) is True
    db.execute(owner_request("insert into zeus_kartbeslut_481(karta_id) values(:'k'::uuid);"),
               agare=fixture["owner"], k=saved["systemkarta_id"])
    assert db.json("select to_jsonb(karta and baslinje and matpunkt and karta_id=:'k'::uuid) "
                   "from zeus_projektstart_481 where project_id=:'p'::uuid;", p=project, k=saved["systemkarta_id"]) is True
    print("G0/481: senaste kartan godkänd av provägaren, baslinje och mätpunkt finns.", flush=True)


def fixture_capacity(db):
    # Samma förutsättningar som ett faktiskt projektbygge, med ogenomförbara nyckelreferenser.
    # Inget hemligt värde eller någon Vault-post skapas. Växelsvar och provider är lokala fixturer.
    db.execute("""
begin;
update zeus_installningar set varde='true' where nyckel in
 ('exekverare.via_vaxel','exekverare.molnet','bygge.molnet','bygge.modellval_auto');
update zeus_installningar set varde='100' where nyckel='moln.tak_sek_per_manad';
insert into agent_workers(name,enabled,capabilities)
select 'zeus-cloud',true,array['board','cloud'] where not exists (select from agent_workers where name='zeus-cloud');
-- 172/188 låter endast en exekverare vara aktiv. Planeringens provworker har redan avslutat uppdraget.
update agent_workers set enabled=(name='zeus-cloud') where enabled is distinct from (name='zeus-cloud');
update zeus_workspaces set status='aktiv', vaxel_pa=true,
  tillatna_leverantorer=array(select distinct k from unnest(tillatna_leverantorer||array['anthropic','moonshot']) k)
where slug='projekt';
update zeus_providers set aktiv=true where id in ('anthropic','moonshot');
-- 190/279:s befintliga testhjälp skapar bara lokala referenser och syntetiska arbetsrollskvitton.
select zeus_testhjalp_projekt_nycklar();
commit;
""")
    assert db.json("select to_jsonb(zeus_moln_hinder());") is None
    for role in ("koda-liten", "koda-stor", "granska"):
        candidates = db.json("""
select count(*) from zeus_modell_ranking('projekt',:'role',true) where eligible and receipt_id is not null;
""", role=role)
        assert candidates > 0, f"279 saknar behörig syntetisk modell för {role}"


def start_worker(db, fixture, github, plan, order):
    project, oid = fixture["project"], order["id"]
    infra = db.json("select public.zeus_projekt_infra_ta(:'r'::bigint);",service=True,r=str(RUN_ID))
    assert infra and infra["project_id"] == project and infra["repo"] == github.repo, infra
    stub = {"status": "klar", "repo_id": "38301232", "repo_sha": github.head(),
            "vercel_project": "prj_G0LokalOrder"}
    result = db.json("select public.zeus_projekt_infra_resultat(:'p'::uuid,:'lease'::uuid,:'r'::bigint,:'stub'::jsonb);",
                     service=True,p=project,lease=infra["lease"],r=str(RUN_ID),stub=stub)
    assert result["status"] == "klar" and result["project_id"] == project
    assert plan["repo_last_sha"] == github.head()
    budget_probe = Path(__file__).with_name("g0_forsta_byggorder_budget.sql")
    blocked = db.json(budget_probe.read_text(), p=project, o=oid)
    shortfall = order["budget_sek"] - 10
    assert shortfall > 0 and blocked == {
        "brist": shortfall, "vantar": True, "order_vald": False,
        "fragor": 1, "efterfragat_belopp": shortfall,
    }, blocked
    print(f"G0: med 10 kr kvar väntade samma order och två svep gav en budgetfråga på {shortfall:g} kr.",
          flush=True)
    next_order = db.json("select to_jsonb(public.zeus_moln_nasta_bygge());")
    if next_order != oid:
        diagnostic = db.json("""
select jsonb_build_object('orderstatus',o.status,'modell',o.bygg_modell,'klass',o.klass,'budget',o.budget_sek,
 'byggare',zeus_byggorder_byggare(o.id),'molnhinder',zeus_moln_hinder(),'vantar',zeus_byggorder_vantar(o.id),
 'projektbudget',zeus_projekt_budget_400(o.project_id),'bundet',zeus_projekt_atagande_400(o.project_id),
 'orderbrist',zeus_order_budgetbrist_400(o.id)) from zeus_byggorder o where o.id=:'o'::uuid;
""", o=oid)
        raise AssertionError(f"Den ordinarie byggkön valde inte första ordern: {diagnostic}")
    job = db.json("select to_jsonb(public.zeus_moln_begar_bygge_intern());")
    assert job, db.json("select to_jsonb(zeus_moln_hinder());")
    from tests.db.g0_orderkvitto_floede import prove_cases
    prove_cases(db, fixture, github, plan, order, job, github.directory)
    payload = db.json("select public.zeus_moln_bygge_start(:'job'::uuid,:'r'::bigint);",
                      service=True,job=job,r=str(RUN_ID))
    assert payload and (payload["order_id"],payload["project_id"],payload["repo"]) == (oid,project,github.repo), payload
    assert payload["del_nr"] == 1 and payload["sokvagar"] == ["docs/specifikation.md"]
    assert db.json("select count(*) from zeus_moln_korningar where byggorder_id=:'o'::uuid and status='startad';",o=oid)==1
    return order | {"molnbygg_payload":payload}


def prove_in_clone(original, fixture, github, plan, directory):
    # Unshare i CI ger testprocessen endast loopback, och nummer 1232 har verifierat databasens nätlösa behållare.
    if {name for _, name in socket.if_nameindex()} != {"lo"}:
        raise RuntimeError("G0:s byggorderprov kräver en egen nätlös Linux-namnrymd.")
    assert original.name == "zeus_selftest_g0_med_produkttester"
    admin = type(original)(original.container,"postgres")
    admin.execute(f"create database {PROBE} template {original.name};")
    db = type(original)(original.container,PROBE)
    try:
        admin.execute(f"alter database {PROBE} set zeus.g0_fixture='local-only';")
        assert db.json("""select to_jsonb(current_database()=:'name' and inet_server_addr() is null
and current_setting('zeus.g0_fixture',true)='local-only' and to_regclass('supabase_migrations.schema_migrations') is null);""",
                       name=PROBE)
        # 383 är nu installerad i den här klonen. Lägg på 456 i rätt ordning,
        # utan att ändra moderklonens separata 383-återställningsprov.
        m456 = Path(__file__).with_name("g0_orderkvitto_456.sql")
        if m456.exists():
            db.execute("begin;\n" + m456.read_text() + "\ncommit;")
            assert db.json("select to_jsonb(count(*)=4 and bool_and(ok)) "
                           "from zeus_selftest_projektlardomar_456();") is True
            db.execute(Path(__file__).with_name("projektlardomar_456.sql").read_text())
            print("G0/456: installerad efter 383; självtest 4/4 och tvåprojekt-/ACL-prov gröna.", flush=True)
        # Moderbasen har 447. Kör nattseriens källkontroller först efter 383 och 456.
        for nr in Path(__file__).with_name("g0_orderkvitto_ordning.txt").read_text().splitlines():
            migration = Path(__file__).with_name(f"g0_orderkvitto_{nr}.sql")
            db.execute("begin;\n" + migration.read_text() + "\ncommit;")
            if nr == "464":
                print("G0: 460–464 installerade efter 447 och 456 i byggorderklonen.", flush=True)
            elif nr == "466":
                assert db.json("select to_jsonb(count(*)=10 and count(*) filter(where ok)=10) "
                               "from zeus_selftest_k1_466();") is True
                print("G0/466: installerad efter 464, självtest 10/10.", flush=True)
            elif nr == "481":
                assert db.json("select to_jsonb(count(*)=10 and count(*) filter(where ok)=10) "
                               "from zeus_selftest_projektstart_481();") is True
                print("G0/481: installerad efter 466, självtest 10/10.", flush=True)
        match = re.search(r"agare constant text := '([^']+)';", OWNER.read_text())
        assert match, "Den etablerade ägarfixturen saknas."
        fixture = fixture | {"owner": json.loads(match.group(1))}
        fixture_project_start(db, fixture)
        fixture_capacity(db)
        order = approval(db,fixture["project"],plan,fixture["owner"])
        print("G0: ett simulerat ägar-ja gav exakt en verklig planbunden byggorder efter två nekade anrop.",flush=True)
        started = start_worker(db, fixture, github, plan, order)
        status = db.json("select to_jsonb(status) from zeus_byggplaner where id=:'id'::uuid;", id=plan["plan"])
        assert status == "godkand"
        evidence = prove_submission(db,fixture,github,plan | {"status": status},started,
                                    directory.parent / "g0-order-work")
        print("G0: " + json.dumps(evidence, ensure_ascii=False, sort_keys=True), flush=True)
    finally:
        admin.execute(f"drop database {PROBE};")
