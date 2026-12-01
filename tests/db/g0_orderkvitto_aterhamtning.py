"""Läs det ofullständiga orderkvittot genom projektledarens ordinarie kö i den kastbara klonen."""
import json
from pathlib import Path


def prove_recovery(db, fixture, plan, order, receipt):
    project = fixture["project"]
    assert db.name.endswith("_order_gron") and receipt["klar"] is False
    if not db.json("select to_jsonb(to_regprocedure('zeus_projektledare_steg_390(uuid)') is not null);"):
        source = Path(__file__).with_name("g0_orderkvitto_390.sql")
        db.execute("begin;\n"+source.read_text()+"\ncommit;")
    assert db.json("select to_jsonb(status) from zeus_byggplaner where id=:'id'::uuid;", id=plan["plan"]) == "klar"
    assert db.json("select count(*) from zeus_moln_korningar where byggorder_id=:'o'::uuid and status in ('begard','startad');",
                   o=order["id"]) == 0
    def rpc(name):
        return db.json(f"select public.{name}(:'p'::uuid);", service=True, p=project)
    def counts():
        return db.json("""
select jsonb_build_object('orders',(select count(*) from zeus_byggorder where project_id=:'p'::uuid),
  'questions',(select count(*) from zeus_agarbeslut where project_id=:'p'::uuid and status='vantar'),
  'cases',(select count(*) from zeus_arende where project_id=:'p'::uuid and kalla='projektslut_orderkvitto'));
""",p=project)
    before = counts()
    assert before["cases"] == 0
    assert rpc("zeus_projektledare_start_390")["lage"] == "redo"
    initial = rpc("zeus_projektledare_steg_390")
    assert initial["lage"] == "vantar_slutbevis" and initial["orsak"] == "byggdelarnas_leveranskvitton_saknas", initial
    assert counts() == before
    # Flytta endast den avslutade planens provklocka över 390:s uttryckliga sexminutersgräns.
    db.execute("""begin;
select set_config('zeus.byggorder_fn','1',true);
update zeus_byggplaner set klar_at=now()-interval '6 minutes 1 second'
where id=:'id'::uuid and status='klar' and klar_at is not null;
commit;""",id=plan["plan"])
    first = rpc("zeus_projektledare_steg_390")
    expected = before | {"cases":1}
    assert first["lage"] == "vantar_slutbevis" and first["orsak"] == "orderkvittoarende_aktivt", first
    assert counts() == expected
    again = rpc("zeus_projektledare_steg_390")
    assert again["arende_id"] == first["arende_id"] and counts() == expected, again
    case = db.json("select to_jsonb(a) from zeus_arende a where id=:'id'::uuid;", id=first["arende_id"])
    row = case["underlag"]["saknade_orderkvitton"]
    assert case["kalla"] == "projektslut_orderkvitto" and case["klass"] == "arbete" and case["ansvarig"] == "codex"
    assert case["underlag"]["plan_id"] == plan["plan"] and case["underlag"]["plan_sha"] == plan["sha"]
    assert len(row) == 1 and row[0]["order_id"] == order["id"] and row[0]["hinder"] == "ofullstandigt_kvitto"
    assert case["status"] in ("oppen","pagar") and case["nasta_atgard"]
    assert db.json("select count(*) from zeus_arende where project_id=:'p'::uuid and kalla='projektslut_verifiering';",p=project)==0
    print("G0 återhämtning 390: " + json.dumps({"läge":again["lage"],"ärende":case["id"],"källa":case["kalla"],
          "ansvarig":case["ansvarig"],"nästa":case["nasta_atgard"],"saknas":row[0]["saknas"],
          "nya_produktsidesordrar":counts()["orders"]-before["orders"],"nya_ägarfrågor":counts()["questions"]-before["questions"]},
          ensure_ascii=False),flush=True)
