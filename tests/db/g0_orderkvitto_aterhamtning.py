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
    assert initial["lage"] == "vantar_agare" and initial["orsak"] == "affarsbeslut_i_ordinarie_beslutsko", initial
    decision_id = initial["agarbeslut_id"]
    question = db.json("""
select jsonb_build_object('id',id,'rubrik',rubrik,'typ',typ,'fragat_av',fragat_av,
 'forklaring',forklaring,'beslutsklass',beslutsklass,'status',status,'vid_ja',vid_ja,'vid_nej',vid_nej)
from zeus_agarbeslut where id=:'q'::uuid and project_id=:'p'::uuid;
""",q=decision_id,p=project)
    assert question["beslutsklass"] == "affar" and question["status"] == "vantar" and question["rubrik"], question
    # Flytta endast den avslutade planens provklocka över 390:s uttryckliga sexminutersgräns.
    db.execute("""begin;
select set_config('zeus.byggorder_fn','1',true);
update zeus_byggplaner set klar_at=now()-interval '6 minutes 1 second'
where id=:'id'::uuid and status='klar' and klar_at is not null;
commit;""",id=plan["plan"])
    again = rpc("zeus_projektledare_steg_390")
    assert again["lage"] == "vantar_agare" and again["orsak"] == initial["orsak"]
    assert again["agarbeslut_id"] == decision_id and counts() == before and not again["arende_id"]
    missing = db.json("select zeus_projektslut_kvitton_390(:'p'::uuid,:'plan'::uuid);",p=project,plan=plan["plan"])
    row, = missing["saknas"]
    assert row["order_id"] == order["id"] and row["hinder"] == "ofullstandigt_kvitto" and not row["moln_aktivt"]
    assert db.json("select count(*) from zeus_arende where project_id=:'p'::uuid and kalla='projektslut_verifiering';",p=project)==0
    print("G0 återhämtning 390: " + json.dumps({"läge":again["lage"],"orsak":again["orsak"],
          "beslut":question,"mottagare":"ägaren i ordinarie beslutskö","saknas":row["saknas"],
          "nya_kvittoarenden":counts()["cases"]-before["cases"],"nya_produktsidesordrar":counts()["orders"]-before["orders"],
          "nya_ägarfrågor":counts()["questions"]-before["questions"]}, ensure_ascii=False),flush=True)
