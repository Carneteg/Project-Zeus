"""Nätlösa App-fel genom projektworkern och den riktiga G0-databasen."""
import contextlib
import io
import json
from unittest.mock import patch

from cloud import github_app, projektbygge, projektpr
from tests.db.g0_forsta_byggorder_git import ORDER_SNAPSHOT
from tests.db.g0_orderkvitto_runner import LocalClient


def prove_app_failure(db, fixture, repo, plan, order, job, variant):
    """Kör verklig installation_token med syntetisk signering och request-fixtur.

    Varje fall får en separat G0-databasklon. Inget nät, repo eller modell anropas.
    """
    assert variant in ("lookup", "token")
    before = db.json(ORDER_SNAPSHOT, order_id=order["id"])
    assert before["order"]["status"] == "planerad"
    assert before["order"]["plan_id"] == plan["plan"] and before["kvitton"] == 0
    base = repo.head()
    client = LocalClient(db)
    real_token = github_app.installation_token
    requests = []
    forbidden_calls = []
    captured = io.StringIO()
    secret = "syntetisk-hemlighet-far-inte-loggas"
    env = {"ZEUS_KORNING_ID": job, "GITHUB_RUN_ID": "123501", "GITHUB_RUN_ATTEMPT": "1",
           "SUPABASE_URL": "lokal-postgresql-socket", "SUPABASE_SERVICE_ROLE_KEY": "lokal-fixtur",
           "ZEUS_BYGGARE_APP_ID": "123", "ZEUS_BYGGARE_APP_KEY": "-----BEGIN " + secret}

    def forbidden(*args, **kwargs):
        forbidden_calls.append(True)
        raise AssertionError("Nät, Git, modell och publicering får inte anropas efter App-fel")

    def request(host, path, headers, maximum, *, method, body=None):
        requests.append((host, path, method, body))
        assert host == "api.github.com" and maximum == 65536
        org, slug = repo.repo.split("/")
        if len(requests) == 1:
            assert method == "GET" and path == "/orgs/" + org + "/installation" and body is None
            if variant == "lookup":
                return 404, ("provider:" + secret).encode()
            return 200, json.dumps({"id": 456, "account": {"login": org}}).encode()
        assert variant == "token" and len(requests) == 2
        assert method == "POST" and path == "/app/installations/456/access_tokens"
        value = json.loads(body)
        assert value["repositories"] == [slug] and value["permissions"] == github_app.BUILD_READ_PERMISSIONS
        return 403, ("provider:" + secret).encode()

    def installation(org, app_id, key, **kwargs):
        assert app_id == "123" and key == env["ZEUS_BYGGARE_APP_KEY"]
        return real_token(org, app_id, key, **kwargs, request=request,
                          sign=lambda _message, _key: b"x" * 64, now=1_700_000_000)

    def prepare(payload, live_db, current_env):
        assert (payload["order_id"], payload["project_id"], payload["repo"]) == (
            order["id"], fixture["project"], repo.repo)
        settings = projektpr._projekt_forbered(payload, live_db, current_env)
        # Behåll den riktiga token-closure som _projekt_forbered just skapade.
        settings.update(request=forbidden, run=forbidden, sandbox=forbidden, github=forbidden,
                        publicering=forbidden, bevis=None, sleep=forbidden)
        return settings

    with contextlib.redirect_stderr(captured), contextlib.redirect_stdout(captured), \
            patch.object(github_app, "installation_token", side_effect=installation), \
            patch.object(projektbygge, "Vaxel", side_effect=forbidden):
        code = projektpr.kor_korning(env, make_client=lambda: client, forbered=prepare,
                                    version="G0 lokalt App-felprov")

    assert code == 1 and not forbidden_calls, (code, forbidden_calls)
    assert len(requests) == (1 if variant == "lookup" else 2)
    output = captured.getvalue()
    assert f"stage={variant} kind=http status={404 if variant == 'lookup' else 403}" in output
    # Jobbloggen är publik (#1742): den visar feltypen, och koden "installation" prövas i databasraden nedan.
    assert "Bygget stoppades: AppTokenError [" in output and secret not in output, output
    assert [name for name, _, _ in client.calls] == [
        "zeus_moln_bygge_start", "zeus_forsok_logga", "zeus_moln_klar"]
    assert not client.rejections, client.rejections

    after = db.json(ORDER_SNAPSHOT, order_id=order["id"])
    row = after["order"]
    assert row["project_id"] == fixture["project"] and row["plan_id"] == plan["plan"]
    assert row["status"] == "planerad" and row["pr_nummer"] is None and row["head_sha"] is None
    assert after["kvitton"] == 0 and after["ordrar"] == before["ordrar"] == 1
    assert repo.head() == base
    result = db.json("""
select jsonb_build_object('task',t.status,'felko',t.i_felko,'error',t.error,
  'run',k.status,'orsak',k.orsak,'run_count',(select count(*) from zeus_moln_korningar k2 where k2.task_id=t.id),
  'forsok_count',(select count(*) from zeus_forsok f where f.task_id=t.id and f.order_id=o.id),
  'forsok_result',(select min(f.resultat) from zeus_forsok f where f.task_id=t.id and f.order_id=o.id),
  'modellkostnad',coalesce(t.cost_sek,0))
from zeus_byggorder o join agent_tasks t on t.id=o.task_id
join zeus_moln_korningar k on k.id=:'job'::uuid and k.task_id=t.id and k.byggorder_id=o.id
where o.id=:'order_id'::uuid;
""", job=job, order_id=order["id"])
    assert result == {"task": "failed", "felko": True, "error": "Bygget stoppades: installation",
                      "run": "misslyckad", "orsak": "bygge_fel", "run_count": 1,
                      "forsok_count": 1, "forsok_result": "fel", "modellkostnad": 0}, result
    assert secret not in json.dumps(result)
    print("G0 App-fel: " + variant + " gav en misslyckad molnkörning och samma order i felkö; "
          "ingen PR, leveranskvitto, modell eller nytt App-anrop.", flush=True)


def prove_no_answer(db, fixture, repo, plan, order, job):
    """GitHub svarar inte alls före start: databasen kör om samma order själv en gång, sedan stannar den i felkön."""
    before = db.json(ORDER_SNAPSHOT, order_id=order["id"])
    limit = db.json("select zeus_installning('exekverare.omforsok');")
    assert limit == 1, limit
    real_token = github_app.installation_token
    requests = []
    env = {"GITHUB_RUN_ATTEMPT": "1", "SUPABASE_URL": "lokal-postgresql-socket",
           "SUPABASE_SERVICE_ROLE_KEY": "lokal-fixtur", "ZEUS_BYGGARE_APP_ID": "123",
           "ZEUS_BYGGARE_APP_KEY": "-----BEGIN syntetisk"}

    def forbidden(*args, **kwargs):
        raise AssertionError("Nät, Git, modell och publicering får inte anropas när GitHub inte svarar")

    def request(host, path, headers, maximum, *, method, body=None):
        requests.append(method)
        raise TimeoutError()

    def installation(org, app_id, key, **kwargs):
        return real_token(org, app_id, key, **kwargs, request=request,
                          sign=lambda _message, _key: b"x" * 64, now=1_700_000_000)

    def prepare(payload, live_db, current_env):
        settings = projektpr._projekt_forbered(payload, live_db, current_env)
        settings.update(request=forbidden, run=forbidden, sandbox=forbidden, github=forbidden,
                        publicering=forbidden, bevis=None, sleep=forbidden)
        return settings

    def run(current_job, run_id):
        requests.clear()
        with contextlib.redirect_stderr(io.StringIO()), contextlib.redirect_stdout(io.StringIO()), \
                patch.object(github_app, "installation_token", side_effect=installation), \
                patch.object(github_app.time, "sleep"), \
                patch.object(projektbygge, "Vaxel", side_effect=forbidden):
            code = projektpr.kor_korning({**env, "ZEUS_KORNING_ID": current_job, "GITHUB_RUN_ID": run_id},
                                        make_client=lambda: LocalClient(db), forbered=prepare,
                                        version="G0 lokalt prov utan svar")
        assert code == 1 and requests == ["GET"] * 4, (code, requests)
        return db.json("""
select jsonb_build_object('task',t.status,'felko',t.i_felko,'forsok',t.forsok,'error',t.error,'order',o.status,
  'vantar',t.nasta_forsok_at > now(),'nasta',zeus_moln_nasta_bygge(),'modellkostnad',coalesce(t.cost_sek,0),
  'signatur',(select f.felsignatur from zeus_forsok f where f.task_id=t.id order by f.id desc limit 1),
  'ordrar',(select count(*) from zeus_byggorder p where p.plan_id=o.plan_id))
from zeus_byggorder o join agent_tasks t on t.id=o.task_id where o.id=:'order_id'::uuid;
""", order_id=order["id"])

    text = "Bygget stoppades: GitHub svarade inte före start (tillfälligt fel)"
    same = {"error": text, "order": "planerad", "nasta": None, "modellkostnad": 0, "signatur": "miljo",
            "ordrar": before["ordrar"]}
    first = run(job, "123601")
    assert first == {**same, "task": "pending", "felko": False, "forsok": 1, "vantar": True}, first
    # Väntetiden har gått, och textuppdraget som zeus_moln_klar hann begära (en byggstart väntar på det) är avslutat.
    # Molnets ordinarie urval tar då samma order, utan att någon trycker på Kör igen.
    db.execute(f"""
begin;
select set_config('zeus.uppdrag_fn','1',true), set_config('zeus.moln_korning_fn','1',true);
update agent_tasks set nasta_forsok_at=now()-interval '1 second'
 where id=(select task_id from zeus_byggorder where id='{order["id"]}');
update zeus_moln_korningar set status='avbruten', klar_at=now(), sekunder=0, kostnad_sek=0
 where byggorder_id is null and status='begard';
commit;
""")
    assert db.json("select to_jsonb(zeus_moln_nasta_bygge());") == order["id"]
    again = db.json("select to_jsonb(zeus_moln_begar_bygge_intern());")
    assert again and again != job, (again, db.json("select to_jsonb(zeus_moln_bygghinder());"))
    second = run(again, "123602")
    assert second == {**same, "task": "failed", "felko": True, "forsok": 2, "vantar": False}, second
    print("G0 utan svar från GitHub: samma order kördes om en gång av databasen och stannade sedan i felkön; "
          "ingen modell, PR eller ny order.", flush=True)
