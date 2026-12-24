"""G0:s första order genom den vanliga molnexekveraren i två separata kopior av samma databas och Git-repo."""
import copy
import json
from pathlib import Path
import shutil
from unittest.mock import patch

from cloud import projektbygge, projektpr
from cloud.test_projektbygge import FakeVaxel, tool
from tests.db.g0_forsta_byggorder_git import DELIVERABLE, PR_NUMBER, ORDER_SNAPSHOT, _forbid_shell, _submit_replay
from tests.db.g0_orderkvitto_git import LocalChecks, document_facts, specification_text
from tests.db.g0_orderkvitto_runner import LocalClient
from tests.db.g0_orderkvitto_376 import publication_for


def model_name(model):
    return f"{model['leverantor']}/{model['modell']}"


def assessment(product):
    # Klassificeringen går genom riktiga 203:s underlag, tolkning, sparande och modellval.
    answer = {"typ": "kod" if product else "text", "svarighet": "lag", "min_niva": 1, "tokens_in": 500, "tokens_out": 100,
              "minuter": 1, "risk_tid": "lag", "dela": False,
              "motivering": "Avgränsad lokal vattensida." if product else "Första plandelen omfattar ett avgränsat tekniskt dokument."}
    return FakeVaxel([[{"type": "text", "text": json.dumps(answer, ensure_ascii=False)}]], kostnad=0)


class ReviewModel:
    """Separat lokal granskarfixtur. Läser faktiskt inlämnat Git-innehåll och alla kriterier i 203-kontexten."""

    def __init__(self, state, model, criteria):
        self.state = state
        self.model = model
        self.modeller = set()
        self.total_sek = 0
        self.criteria = criteria

    def create(self, **request):
        state = self.state
        family, = request["las_familjer"]  # en familj i taget, aldrig byggarens
        assert family != state["builder"].split("/")[0]
        if family != self.model.split("/")[0]:  # orderns valda granskare saknas i klassen granska
            self.model = family + "/lokal-granskarfixtur"
        self.modeller.add(self.model)
        head = state["head"]
        git = state["repo"].git
        path = state["path"]
        assert git("show", f"{head}:{path}") != git("show", f"{state['base']}:{path}", allowed_failure=True)
        other = DELIVERABLE if state["product"] else "index.html"
        assert git("show", f"{head}:{other}") == git("show", f"{state['base']}:{other}")
        assert "## Diff" in request["messages"][0]["content"] and path in request["messages"][0]["content"]
        for item in self.criteria:
            assert f"{item['nr']}. {item['text']}" in request["messages"][0]["content"]
        state["review"] = next(iter(self.modeller))
        findings = state["adapter"].facts
        assert findings is not None
        if state["product"]:
            reason = "Den lokala sidan har prövats i Chromium med syntetiska mätvärden och feldata."
        else:
            reason = ("Specifikationens sex sakprov är uppfyllda." if all(findings.values())
                      else "Specifikationens sakprov faller: " + ", ".join(k for k, ok in findings.items() if not ok) + ".")
            reason += " Startsidan är fortfarande projektmallen och styrker inget av de tre produktkraven."
        changed = set(git("diff","--name-only",state["base"],head).decode().splitlines())
        journal = projektbygge.journal_path(state["payload"])
        paths = {path, journal, projektbygge.order_path(state["payload"])}
        verified = {
            "Ordern är uppfylld: målet och varje klart-när är gjorda och syns i diffen.": all(findings.values()),
            "Det finns prov (tester eller en körd kontroll) som visar att ändringen fungerar.": all(findings.values()),
            "Inga ändringar utanför orderns mål och sökvägar.": changed == paths,
            "Byggjournalen är uppdaterad med vad som byggdes och vad nästa del behöver veta.":
                "Nästa del" in git("show",f"{head}:{journal}").decode(),
        }
        assert {k["text"] for k in self.criteria} == set(verified), self.criteria
        verdict = [dict(nr=item["nr"], uppfyllt=verified[item["text"]],
                        motivering="Prövat i det inlämnade Git-trädet och det separata sakprovet.")
                   for item in self.criteria]
        state["review_ok"] = all(verified.values())
        return {"content": [tool("utlatande", 1, godkand=state["review_ok"], motivering=reason, kriterier=verdict,
                                 fynd=[] if state["review_ok"] else [{"typ": "sakfel", "text": reason}])]}


def full_run(database, fixture, repo, plan, order, job, red, *, product=False,
             prepare_publication=publication_for, expected_publication="ofullstandig"):
    client = LocalClient(database)
    base = repo.head()
    state = {"calls": [], "base": base, "head": None, "repo": repo, "review": None, "publication": None}
    path = "index.html" if product else DELIVERABLE
    state.update(product=product, path=path)
    run_id = 123702 if product else 123501

    def on_submitted(head):
        if state["head"] is not None:
            assert state["head"] == head
            return
        before = database.json(ORDER_SNAPSHOT, order_id=order["id"])
        row = before["order"]
        assert row["status"] == "granskas" and row["plan_id"] == plan["plan"]
        assert row["head_sha"] == head and row["pr_nummer"] > 0 and before["kvitton"] == 0 and before["ordrar"] == 1
        submitted, = [args for name, args, _ in client.calls if name == "zeus_byggorder_inlamnad"]
        _submit_replay(database, submitted, before)
        state["head"] = head

    def configure(payload, live_db, env):
        assert (payload["order_id"], payload["project_id"], payload["repo"]) == (order["id"], fixture["project"], repo.repo)
        assert payload["sokvagar"] == plan["del"]["sokvagar"] == [path]
        assert payload["klart_nar"] == plan["del"]["klart_nar"] and payload["forsok"] == 0
        settings = projektpr._projekt_forbered(payload, live_db, env)
        facts = document_facts
        if product:
            from tests.db.g0_orderkvitto_vattenprov import water_facts
            def facts(source_repo, head):
                return water_facts(source_repo.directory, head, payload["slug"])
        adapter = LocalChecks(repo, payload["slug"], run_id, on_submitted=on_submitted,
                              number=PR_NUMBER + int(product), facts=facts)
        state.update(payload=payload, adapter=adapter)
        publish = prepare_publication(database, repo, state)

        def publication(*args, **kwargs):
            result = publish(*args, **kwargs)
            state["publication"] = result
            return result
        settings.update(tokens=adapter.token, request=adapter.request, run=adapter.run_git,
                        sandbox=_forbid_shell, bevis=None, sleep=lambda _: None, publicering=publication)
        return settings

    def use_fixture(_url, _key, *, workspace, task_id, klass, prompt_version):
        payload = state["payload"]
        assert workspace == "projekt" and task_id == payload["task_id"]
        state["calls"].append(prompt_version)
        if prompt_version == "zeus_forbedomning_v1":
            assert klass == "klassa"
            return assessment(product)
        if prompt_version == "zeus_projektbygge_v1":
            assert klass == payload["klass"]
            journal_path = projektbygge.journal_path(payload)
            previous_journal = (repo.git("show", f"{base}:{journal_path}", allowed_failure=True) or b"").decode()
            if product:
                source = Path(__file__).with_name("g0_orderkvitto_vatten") / "index.html"
                text = source.read_text().replace("{{slug}}", payload["slug"])
                note = "Skrev och provade vattensidan med syntetiska mätvärden. Nästa del behöver verifiera riktiga mätdata och publicering."
            else:
                text = specification_text(payload)
                note = "Skrev specifikationen. Nästa del måste bygga den publika användarsidan."
                if red:
                    text = f"# {payload['titel']}\n\n## Klart när\n" + "\n".join(payload["klart_nar"]) + "\n"
            journal = (previous_journal or "# Byggjournal") + f"\n\n## Del {payload['del_nr']}: {payload['titel']}\n{note}\n"
            builder = FakeVaxel([
                [tool("write_file", 1, sokvag=path, innehall=text)],
                [tool("write_file", 2, sokvag=journal_path, innehall=journal),
                 tool("klar", 3, sammanfattning=f"{path} är inlämnad för lokalt prov.")],
            ], kostnad=0)
            builder.modeller = {model_name(payload["bygg"])}
            state["builder"] = next(iter(builder.modeller))
            return builder
        assert prompt_version == "zeus_projektgranskning_v1" and klass == "granska"
        contexts = [result for name, _, result in client.calls if name == "zeus_byggorder_kontext"]
        assert len(contexts) == 1
        reviewer = payload.get("granskare")
        if reviewer:
            name = model_name(reviewer)
        else:
            other = [r for r in state["families"] if r != payload["bygg"]["leverantor"]]
            assert other
            name = other[0] + "/lokal-granskarfixtur"
        assert name.split("/")[0] != state["builder"].split("/")[0]
        return ReviewModel(state, name, contexts[0]["kriterier"])

    state["families"] = [row["provider"] for row in client.table("zeus_routing").select("provider")
                         .eq("klass", "granska").order("ordning").execute().data]
    env = {"ZEUS_KORNING_ID": job, "GITHUB_RUN_ID": str(run_id), "GITHUB_RUN_ATTEMPT": "1",
           "SUPABASE_URL": "lokal-postgresql-socket", "SUPABASE_SERVICE_ROLE_KEY": "lokal-fixtur"}
    with patch.object(projektbygge, "Vaxel", use_fixture):
        code = projektpr.kor_korning(env, make_client=lambda: client, forbered=configure, version="G0-orderns lokala prov")
    assert code == 0, (code, state["calls"], [name for name, _, _ in client.calls])
    canonical = ["zeus_moln_bygge_start", "zeus_byggorder_forbedomning_underlag",
                 "zeus_byggorder_forbedomning_spara", "zeus_byggorder_inlamnad", "zeus_byggorder_granskad",
                 "zeus_forsok_logga", "zeus_moln_klar"]
    observed = [name for name, _, _ in client.calls if name in canonical]
    assert not client.rejections, client.rejections
    assert observed == canonical, observed
    submitted = database.json(ORDER_SNAPSHOT, order_id=order["id"])
    row = submitted["order"]
    counts = database.json("""
select jsonb_build_object('run',k.status,'task',t.status,'attempts',count(f.id),
                          'result',min(f.resultat),'logged_head',min(f.head_sha))
from zeus_moln_korningar k join agent_tasks t on t.id=k.task_id
left join zeus_forsok f on f.task_id=t.id and f.order_id=k.byggorder_id
where k.id=:'id'::uuid group by k.status,t.status;
""", id=job)
    assert counts == {"run":"klar", "task":"completed", "attempts":1,
                      "result":"underkand" if red else "godkand", "logged_head":state["head"]}, counts
    if red:
        prove_factual_error(database, repo, order, row, state, submitted, base)
        return state
    assert row["status"] == "godkand" and row["head_sha"] == row["verifierad_sha"] == state["head"], row
    assert repo.head() != base and repo.git("rev-parse", repo.head()+"^").decode() == base
    assert repo.git("rev-parse", repo.head()+"^{tree}") == repo.git("rev-parse",state["head"]+"^{tree}")
    adapter = state["adapter"]
    assert adapter.ci_ok and all(adapter.facts.values())
    assert state["review"] and state["review_ok"] and not adapter.comments
    assert state["publication"]["utfall"] == expected_publication and submitted["kvitton"] == 1
    print("G0 orderprov " + json.dumps({"sokvag":path,"sakprov":adapter.facts,"mall_ci":adapter.ci_ok,"projekt":fixture["project"],
          "plan":plan["plan"],"order":order["id"],"head":state["head"],"main":repo.head(),
          "granskarfamilj":state["review"],"granskning":"godkand","forsok":counts,
          "saknas":state["publication"]["kvitto"]["saknas"],"produkt_verifierad":False}, ensure_ascii=False),flush=True)
    return state


def prove_factual_error(database, repo, order, row, state, submitted, base):
    """Ägarbeslutet 2026-12-24: grön CI men ett sakfel. Inget mergas eller publiceras, och en rättning bär sakfelet."""
    adapter = state["adapter"]
    assert adapter.ci_ok and not any(adapter.facts.values()) and state["review"] and not state["review_ok"]
    assert row["status"] == "underkand" and row["utfall"].startswith(projektpr.SAKFEL_PREFIX), row
    assert row["verifierad_sha"] is None and repo.head() == base, row
    assert state["publication"] is None and submitted["kvitton"] == 0
    assert len(adapter.comments) == 1 and "stoppar mergen" in adapter.comments[0], adapter.comments
    corrections = database.json("""
select coalesce(jsonb_agg(jsonb_build_object('forsok',forsok,'mal',mal)),'[]') from zeus_byggorder where foregaende=:'id'::uuid;
""", id=order["id"])
    assert len(corrections) == 1 and corrections[0]["forsok"] == 1 and "Sakfel: Specifikationens" in corrections[0]["mal"], corrections
    print("G0 orderprov: sakfel stoppade mergen, rättning 1 bär felet", flush=True)


def prove_product_order(case, fixture, repo, plan, order, job, *, webbprov=(),
                        prepare_publication=publication_for, expected_publication="ofullstandig"):
    from tests.db.g0_orderkvitto_ny_baslinje import next_product_order
    from tests.db.g0_orderkvitto_vattenprov import water_facts
    site_plan, site_order = next_product_order(case, fixture, repo, plan, fixture["owner"], webbprov=webbprov)
    assert site_order["id"] != order["id"] and site_plan["repo_last_sha"] == repo.head()
    queued = case.json("""
    select coalesce(jsonb_agg(id),'[]') from zeus_moln_korningar
    where byggorder_id=:'o'::uuid and status='begard';
    """, o=site_order["id"])
    if queued:
        site_job, = queued
    else:
        assert case.json("select to_jsonb(zeus_moln_nasta_bygge());") == site_order["id"]
        site_job = case.json("select to_jsonb(zeus_moln_begar_bygge_intern());")
    if not site_job or site_job == job:
        pending = case.json("""
    select jsonb_build_object('bygghinder',zeus_moln_bygghinder(),'aktiva',coalesce((
      select jsonb_agg(jsonb_build_object('korning',k.id,'order',k.byggorder_id,'status',k.status,
        'uppdrag',t.id,'uppdragsstatus',t.status,'uppdragsrubrik',left(t.goal,160)))
      from zeus_moln_korningar k join agent_tasks t on t.id=k.task_id where k.status in ('begard','startad')), '[]'));
    """)
        raise AssertionError(f"Vattenordern saknade en ny molnkörning: {pending}")
    site = full_run(case, fixture, repo, site_plan, site_order, site_job, False, product=True,
                    prepare_publication=prepare_publication, expected_publication=expected_publication)
    observed = water_facts(repo.directory, repo.head(), site["payload"]["slug"])
    assert observed == site["adapter"].facts
    print("G0 SYNTHETISKT lokalt produktprov på den andra orderns squashade Git-revision: "
          + json.dumps({"head":site["head"],"squash":repo.head(),"observationer":observed,
                        "publicering":site["publication"]["utfall"]}, ensure_ascii=False), flush=True)
    return site


def prove_cases(db, fixture, github, plan, order, job, directory):
    admin = type(db)(db.container, "postgres")
    assert db.name == "zeus_selftest_g0_med_produkttester_order"
    from tests.db.g0_orderkvitto_appfel import prove_app_failure, prove_no_answer
    for variant in ("lookup", "token", "tyst"):
        name = db.name + "_app_" + variant
        admin.execute(f"create database {name} template {db.name};")
        try:
            admin.execute(f"alter database {name} set zeus.g0_fixture='local-only';")
            case = type(db)(db.container, name)
            if variant == "tyst":
                prove_no_answer(case, fixture, github, plan, order, job)
            else:
                prove_app_failure(case, fixture, github, plan, order, job, variant)
        finally:
            admin.execute(f"drop database {name};")
    for variant in ("rod", "gron"):
        name = db.name + "_" + variant
        admin.execute(f"create database {name} template {db.name};")
        try:
            admin.execute(f"alter database {name} set zeus.g0_fixture='local-only';")
            case = type(db)(db.container, name)
            repo = copy.copy(github)
            repo.directory = directory.parent / ("g0-kvitto-" + variant)
            shutil.copytree(github.directory, repo.directory)
            assert repo.head() == github.head() == plan["repo_last_sha"]
            state = full_run(case, fixture, repo, plan, order, job, variant == "rod")
            if variant == "gron":
                from tests.db.g0_orderkvitto_aterhamtning import prove_recovery
                prove_recovery(case, fixture, plan, order, state["publication"])
                from tests.db.g0_orderkvitto_korsprov import snapshot_for_cross
                with snapshot_for_cross(case, repo, fixture, plan, order, job) as run_cross:
                    prove_product_order(case, fixture, repo, plan, order, job)
                    run_cross()
        finally:
            admin.execute(f"drop database {name};")
