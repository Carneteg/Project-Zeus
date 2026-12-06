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
    # 410 (ägargrinden per åtgärdsklass): ett väntande affärskort stoppar bara hela projektledaren när dess klass är
    # okand. Avsiktsfrågan (riktning) blir ett hinder hos tobias, och 390 går vidare till slutbeviset. Utan 410 väntar
    # projektledaren på kortet i ordinarie beslutskö som förut.
    if db.json("select to_jsonb(to_regprocedure('public.zeus_agarkort_atgardsklass_410(text,text,uuid)') is not null);"):
        assert initial["lage"] == "vantar_slutbevis", initial
        return prove_recovery_410(db, fixture, plan, order, before, counts, rpc, initial)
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
    return answer_existing_intent(db, fixture, plan, order, decision_id, before, counts, rpc)


def prove_recovery_410(db, fixture, plan, order, before, counts, rpc, initial):
    project = fixture["project"]
    assert initial["orsak"] == "byggdelarnas_leveranskvitton_saknas" and not initial["agarbeslut_id"], initial
    assert not initial["arende_id"] and counts() == before, initial
    cards = db.json("""
select coalesce(jsonb_agg(jsonb_build_object('id',b.id,'bunt',b.bunt,'kategori',b.kategori,
  'klass',public.zeus_agarkort_atgardsklass_410(b.kategori,b.rubrik,b.byggplan_id),
  'hinder',(select jsonb_build_object('agare',h.agare,'klass',h.atgardsklass,'kriterium',h.klart_kriterium)
            from zeus_projektledare_hinder_410 h where h.project_id=b.project_id and h.status='oppen'
             and h.ref->>'agarbeslut_id'=b.id::text limit 1)) order by b.skapad_at), '[]'::jsonb)
from zeus_agarbeslut b where b.project_id=:'p'::uuid and b.status='vantar' and b.beslutsklass='affar';
""", p=project)
    print("G0 väntande affärskort efter 410: " + json.dumps(cards, ensure_ascii=False), flush=True)
    assert cards and all(c["klass"] != "okand" for c in cards), cards
    assert [c["klass"] for c in cards if c["bunt"] == "agarens_avsikt"] == ["riktning"], cards
    missing = db.json("select zeus_projektslut_kvitton_390(:'p'::uuid,:'plan'::uuid);",p=project,plan=plan["plan"])
    row, = missing["saknas"]
    assert row["order_id"] == order["id"] and row["hinder"] == "ofullstandigt_kvitto" and not row["moln_aktivt"]
    assert db.json("select count(*) from zeus_arende where project_id=:'p'::uuid and kalla='projektslut_verifiering';",p=project)==0
    # Flytta endast den avslutade planens provklocka över 390:s uttryckliga sexminutersgräns.
    db.execute("""begin;
select set_config('zeus.byggorder_fn','1',true);
update zeus_byggplaner set klar_at=now()-interval '6 minutes 1 second'
where id=:'id'::uuid and status='klar' and klar_at is not null;
commit;""",id=plan["plan"])
    first = rpc("zeus_projektledare_steg_390")
    second = rpc("zeus_projektledare_steg_390")
    assert first["lage"] == second["lage"] == "vantar_slutbevis", (first, second)
    assert first["arende_id"] and first["arende_id"] == second["arende_id"]
    assert counts()["orders"] == before["orders"] and counts()["questions"] == before["questions"]
    assert counts()["cases"] == before["cases"] + 1
    case = db.json("""
select jsonb_build_object('id',id,'kalla',kalla,'klass',klass,'ansvarig',ansvarig,
  'plan',underlag->>'plan_id','saknas',underlag->'saknade_orderkvitton')
from zeus_arende where id=:'c'::uuid and project_id=:'p'::uuid;
""", c=first["arende_id"], p=project)
    assert case["kalla"] == "projektslut_orderkvitto" and case["klass"] == "arbete" and case["ansvarig"] == "codex", case
    assert case["plan"] == plan["plan"] and [r["order_id"] for r in case["saknas"]] == [order["id"]], case
    print("G0 återhämtning 390 med 410: " + json.dumps(
        {"läge": first["lage"], "väntande_kort": cards, "saknas": row["saknas"], "samma_arende_vid_omstart": case,
         "nya_produktordrar": 0, "nya_ägarfrågor": 0, "produkt_slutattesterad": False},
        ensure_ascii=False), flush=True)
    # Ägaren svarar på den väntande avsiktsfrågan som förut; nästa baslinje bygger på de nio svaren.
    intent_card, = [c for c in cards if c["bunt"] == "agarens_avsikt"]
    assert intent_card["hinder"] and intent_card["hinder"]["agare"] == "tobias", cards
    intent = intent_card["id"]
    answered = answer_existing_intent(db, fixture, plan, order, intent, before, counts, rpc)
    assert answered["id"] == case["id"], (answered, case)
    assert db.json("""
select count(*) from zeus_projektledare_hinder_410 where project_id=:'p'::uuid and status='oppen'
 and ref->>'agarbeslut_id'=:'d';
""", p=project, d=intent) == 0
    return answered


def answer_existing_intent(db, fixture, plan, order, decision, before, counts, rpc):
    from tests.db.g0_forsta_byggorder import owner_request

    project = fixture["project"]
    answers = {
        "syfte": "Visa vattenstånd och badtemperatur enligt mandatet i den isolerade simuleringen.",
        "malgrupp": "Den som läser en lokal mätning i den isolerade simuleringen.",
        "intaktsmodell": "Ingen försäljning i den isolerade simuleringen.",
        "tillvaxtmal": "Inga rekryteringsåtgärder i den isolerade simuleringen.",
        "exit_agande": "Ingen förändring av ägandet i den isolerade simuleringen.",
        "marknadsposition": "En enkel ortsbunden vattensida i den isolerade simuleringen.",
        "framgang": "De tre redan låsta kriterierna fungerar med syntetiska mätdata.",
        "hemsida": "Ja, endast den redan beställda lokala vattensidan.",
        "adminsida": "Nej",
    }
    keys = db.json("select to_jsonb(nycklar) from zeus_avsikt_fraga_rad where project_id=:'p'::uuid and agarbeslut_id=:'d'::uuid;",
                   p=project, d=decision)
    assert len(keys) == len(answers) and set(keys) == answers.keys(), keys
    result = db.execute(owner_request("select public.zeus_agarbeslut_svara(:'d'::uuid,'ja',:'answer');"),
                        agare=fixture["owner"], d=decision,
                        answer="\n".join(f"{key}: {answers[key]}" for key in keys))
    assert result.returncode == 0
    observed = db.json("""
select jsonb_object_agg(nyckel,varde) from zeus_projekt_avsikt
where project_id=:'p'::uuid and agarbeslut_id=:'d'::uuid and status='gallande' and kalla='agaren';
""", p=project, d=decision)
    assert observed == answers, observed
    assert db.json("select to_jsonb(status) from zeus_agarbeslut where id=:'d'::uuid;", d=decision) == "verkstalld"
    first = rpc("zeus_projektledare_steg_390")
    second = rpc("zeus_projektledare_steg_390")
    assert first["lage"] == second["lage"] == "vantar_slutbevis", (first, second)
    assert first["arende_id"] and first["arende_id"] == second["arende_id"]
    assert counts()["orders"] == before["orders"] and counts()["cases"] == before["cases"] + 1
    case = db.json("""
select jsonb_build_object('id',id,'kalla',kalla,'klass',klass,'ansvarig',ansvarig,
  'plan',underlag->>'plan_id','saknas',underlag->'saknade_orderkvitton')
from zeus_arende where id=:'c'::uuid and project_id=:'p'::uuid;
""", c=first["arende_id"], p=project)
    assert case["kalla"] == "projektslut_orderkvitto" and case["klass"] == "arbete" and case["ansvarig"] == "codex", case
    assert case["plan"] == plan["plan"] and [r["order_id"] for r in case["saknas"]] == [order["id"]], case
    print("G0 efter simulerat ägarsvar: " + json.dumps(
        {"beslut": decision, "sparade_svar": len(observed), "steg": second["lage"],
         "samma_arende_vid_omstart": case, "nya_produktordrar": 0, "produkt_slutattesterad": False},
        ensure_ascii=False), flush=True)
    return case
