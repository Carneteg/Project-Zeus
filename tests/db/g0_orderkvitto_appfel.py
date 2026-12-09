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
    assert "Bygget stoppades: installation" in output and secret not in output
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
