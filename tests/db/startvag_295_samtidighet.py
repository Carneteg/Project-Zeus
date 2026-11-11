"""295: samtidighetsprov för startvägen (287) med verkliga sessioner. Körs av tests/db/selftest.sh mot en kastbar
kopia av testdatabasen (provet committar sina fixturer). Fem fall:
  K  kontroll: reservationen finns redan -> inget kort väcks.
  L  startvägen väntar på kortets radlås medan en reservation kommer in -> reservationen väntar på parets lås och
     nekas sedan av reservationsvakten; kortet väcks, ingen reservation finns.
  O  reservationen är öppen (inte committad) när startvägen körs -> startvägen väntar på parets lås och väcker inte.
  O utan kort: samma, och inget kort läggs.
  E  reservation efter väckning nekas.
Före 295 gav L och O både en reservation och ett väckt kort; 273:s claim ställde då kortet i reconcile och 279:s
grind stängde leverantörens alla modeller i arbetsytan."""
import json, os, subprocess, sys, time, uuid
ENV = dict(os.environ)
assert ENV.get("PGDATABASE"), "PGDATABASE krävs: en kastbar kopia, provet committar sina fixturer"

def q(sql, ok=True):
    try:
        r = subprocess.run(["psql", "-X", "-q", "-A", "-t", "-v", "ON_ERROR_STOP=1", "-c", sql], env=ENV, capture_output=True, text=True, timeout=25)
    except subprocess.TimeoutExpired:
        return "TIDSGRÄNS 25 s (väntade på lås)"
    if ok and r.returncode: raise SystemExit("SQL-fel: " + r.stderr[-600:] + "\n" + sql[:300])
    return r.stdout.strip() if not r.returncode else "FEL: " + r.stderr.strip()[-300:]

class Session:
    def __init__(self, namn):
        self.namn = namn
        self.p = subprocess.Popen(["psql", "-X", "-q", "-A", "-t", "-v", "ON_ERROR_STOP=0"], env={**ENV, "PGAPPNAME": "prov287-" + namn},
                                  stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    def skicka(self, sql):
        self.p.stdin.write(sql + "\n"); self.p.stdin.flush()
    def stang(self):
        self.p.stdin.close(); ut = self.p.stdout.read(); self.p.wait(); return ut.strip()

def vantar(namn):
    for _ in range(40):
        if q("select count(*) from pg_stat_activity where application_name='prov287-%s' and wait_event_type='Lock'" % namn) == "1": return True
        time.sleep(0.1)
    return False

def fixtur(med_kort):
    slug = "prov-287-" + uuid.uuid4().hex[:16]
    ut = q("""
do $$
declare w uuid; s record; v_p text; v_m text; v_k text; syskon text;
begin
  perform set_config('request.jwt.claims','',true);
  update zeus_installningar set varde='false' where nyckel='nodstopp';
  update zeus_installningar set varde='true' where nyckel='vaxel.connection_recovery.v1';
  insert into zeus_workspaces (slug,name,mandate,monthly_budget_sek,status,is_test,vaxel_pa,tillatna_leverantorer)
  values ('%(slug)s','prov 287 samtidighet','autonom',100,'aktiv',true,true,
          array(select distinct t.provider from zeus_routing t where t.klass in ('koda-liten','koda-stor'))) returning id into w;
  perform set_config('zeus.secret_fn','1',true);
  insert into zeus_secrets (grupp_id,workspace_id,kind,label,vault_secret_id,last4,status)
  select gen_random_uuid(), w, t.provider, 'prov 287', gen_random_uuid(), 'xxxx', 'fungerar'
    from (select distinct provider from zeus_routing where klass in ('koda-liten','koda-stor')) t;
  perform set_config('zeus.secret_fn','',true);
  -- en väg vars leverantör har minst en modell till i byggklasserna (syskonet)
  select x.provider, x.model, x.klass into v_p, v_m, v_k
    from (select y.provider, y.model, 'koda-liten' as klass, y.ordning from zeus_modell_ranking('%(slug)s','koda-liten',true) y where y.reason='fresh_role_receipt_missing'
          union all select y.provider, y.model, 'koda-stor', y.ordning from zeus_modell_ranking('%(slug)s','koda-stor',true) y where y.reason='fresh_role_receipt_missing') x
   where exists (select 1 from zeus_routing r where r.provider=x.provider and r.model<>x.model and r.klass in ('koda-liten','koda-stor'))
   order by x.ordning, x.provider, x.model limit 1;
  if v_p is null then raise exception 'ingen väg med syskon'; end if;
  select r.model into syskon from zeus_routing r where r.provider=v_p and r.model<>v_m and r.klass in ('koda-liten','koda-stor') order by r.model limit 1;
  set local session_replication_role = replica;
  insert into zeus_vaxel_log (workspace_id,klass,provider,model,status,kostnad_sek,tokens_in,tokens_out,created_at)
  values (w,'klassa',v_p,v_m,'klar',0,2,2, now() - interval '2 days');
  if %(kort)s then
    select k.id, k.grupp_id, k.nyckel_satt_den into s from zeus_secrets k where k.workspace_id=w and k.kind=v_p and k.aktiv;
    insert into zeus_modellanslutningar (workspace_id,provider,model,access_path,klass,capability,status,reason,secret_id,secret_group,secret_set_at)
    values (w,v_p,v_m,'vaxel',v_k,'tools','available','temporary',s.id,s.grupp_id,s.nyckel_satt_den);
  end if;
  set local session_replication_role = origin;
  raise notice 'FIX %%', jsonb_build_object('w',w,'p',v_p,'m',v_m,'k',v_k,'syskon',syskon);
end $$;""" % {"slug": slug, "kort": "true" if med_kort else "false"}, ok=False)
    r = subprocess.run(["psql", "-X", "-q", "-A", "-t", "-c",
        "select jsonb_build_object('w',w.id,'kand',(select jsonb_agg(k) from zeus_kvitto_startvag_kandidater_287('%s') k)) from zeus_workspaces w where w.slug='%s'" % (slug, slug)], env=ENV, capture_output=True, text=True)
    return slug, ut, r.stdout.strip()

RES = "insert into zeus_vaxel_log (workspace_id,klass,provider,model,status,kostnad_sek,idempotency_key,exekverare,styrkontrakt_version,styrkontrakt_sha256) select '%(w)s','%(k)s','%(p)s','%(m)s','reserverad',0.01,'prov287-%(n)s','prov287',version,sha256 from zeus_styrkontrakt_aktiv();"

def lage(f):
    return json.loads(q("""select jsonb_build_object(
      'kort',(select jsonb_agg(jsonb_build_object('model',c.model,'status',c.status,'steg',c.blocked_step)) from zeus_modellanslutningar c where c.workspace_id='%(w)s'),
      'reserverade',(select count(*) from zeus_vaxel_log l where l.workspace_id='%(w)s' and l.status='reserverad'),
      'kandidater',(select count(*) from zeus_kvitto_startvag_kandidater_287('%(slug)s')))""" % f))

def efter(f):
    claim = q("set request.jwt.claims = '{\"role\":\"service_role\"}';  select zeus_modellanslutning_claim((select id from zeus_modellanslutningar where workspace_id='%(w)s' and model='%(m)s'))" % f, ok=False)
    grind = q("set request.jwt.claims = '{\"role\":\"service_role\"}';  select zeus_modellanslutning_gate('%(w)s','%(p)s','%(syskon)s')" % f, ok=False)
    egen = q("set request.jwt.claims = '{\"role\":\"service_role\"}';  select zeus_modellanslutning_gate('%(w)s','%(p)s','%(m)s')" % f, ok=False)
    return {"claim": claim[-200:], "kort_efter_claim": lage(f)["kort"], "grind_syskon": grind, "grind_egen": egen}

def las_fix(slug, med_kort):
    r = subprocess.run(["psql", "-X", "-q", "-A", "-t", "-c", """
      select jsonb_build_object('w',w.id,'p',l.provider,'m',l.model,'k',coalesce((select c.klass from zeus_modellanslutningar c where c.workspace_id=w.id),
        (select k.klass from zeus_kvitto_startvag_kandidater_287(w.slug) k where k.model=l.model)),
        'syskon',(select r.model from zeus_routing r where r.provider=l.provider and r.model<>l.model and r.klass in ('koda-liten','koda-stor') order by r.model limit 1))
      from zeus_workspaces w join zeus_vaxel_log l on l.workspace_id=w.id where w.slug='%s'""" % slug], env=ENV, capture_output=True, text=True)
    f = json.loads(r.stdout.strip()); f["slug"] = slug; return f

ut = {}
for fall, med_kort in (("K", True), ("L", True), ("O", True), ("O_utan_kort", False), ("E", True)):
    slug, logg, kand = fixtur(med_kort)
    try: f = las_fix(slug, med_kort)
    except Exception as e: raise SystemExit("fixturen gick inte att läsa: %s\n%s\n%s" % (e, logg[-800:], kand))
    f["n"] = fall + "-" + uuid.uuid4().hex[:8]
    print("fall", fall, file=sys.stderr, flush=True)
    res = {"par": f["p"] + "/" + f["m"], "syskon": f["syskon"], "fore": lage(f)}
    if fall == "K":
        res["reservation"] = q(RES % f, ok=False) or "ok"
        res["startvag"] = q("select zeus_kvitto_startvag_287('%(slug)s')" % f, ok=False)
    elif fall == "E":
        res["startvag"] = q("select zeus_kvitto_startvag_287('%(slug)s')" % f, ok=False)
        res["reservation_efter_vackning"] = q(RES % f, ok=False) or "ok (släpptes igenom)"
    elif fall == "L":
        a, b, c = Session("A"), Session("B"), Session("C")
        a.skicka("begin; select id from zeus_modellanslutningar where workspace_id='%(w)s' and model='%(m)s' for update;" % f)
        time.sleep(0.5)
        b.skicka("select zeus_kvitto_startvag_287('%(slug)s');" % f)
        res["B_vantar_pa_las"] = vantar("B")
        c.skicka(RES % f)
        res["C_vantar_pa_las"] = vantar("C")
        a.skicka("commit;"); a.stang()
        res["startvag"] = b.stang()
        res["C"] = c.stang() or "ok (committad)"
    else:
        c, b = Session("C"), Session("B")
        c.skicka("begin; " + RES % f); time.sleep(1.0)
        res["C_oppen_reservation"] = q("select count(*) from pg_stat_activity where application_name='prov287-C' and state='idle in transaction'") == "1"
        b.skicka("select zeus_kvitto_startvag_287('%(slug)s');" % f)
        res["B_vantar_pa_las"] = vantar("B")
        if res["B_vantar_pa_las"]:
            res["B_vantar_pa"] = q("select string_agg(distinct l.locktype||':'||l.mode||':'||coalesce(l.relation::regclass::text,''), ', ') from pg_locks l join pg_stat_activity a using (pid) where a.application_name='prov287-B' and not l.granted")
        c.skicka("commit;"); res["C"] = c.stang() or "ok (committad efter att startvägen startat)"
        res["startvag"] = b.stang()
    res["efter"] = lage(f)
    res.update(efter(f))
    ut[fall] = res
print(json.dumps(ut, ensure_ascii=False, indent=1))

# ---- 295: vad som ska gälla. Ingen ordning får ge både en reservation och ett väckt eller nytt kort.
fel = []
def krav(villkor, text):
    if not villkor: fel.append(text)
def status(r, nyckel="efter"):
    k = r[nyckel]["kort"] if nyckel == "efter" else r[nyckel]
    return k[0]["status"] if k else None
K, L, O, ON, E = ut["K"], ut["L"], ut["O"], ut["O_utan_kort"], ut["E"]
krav(K["reservation"] == "ok" and '"vackta": 0' in K["startvag"] and status(K) == "available", "K: kontrollen väckte kortet")
krav(L["B_vantar_pa_las"] and L["C_vantar_pa_las"], "L: startvägen eller reservationen väntade inte på lås")
krav('"vackta": 1' in L["startvag"] and "väntar på verifierat kontrollprov" in L["C"] and L["efter"]["reserverade"] == 0,
     "L: reservationen gick igenom trots att kortet väcktes")
krav(O["C_oppen_reservation"] and O["B_vantar_pa_las"], "O: startvägen väntade inte på den öppna reservationen")
krav('"vackta": 0' in O["startvag"] and status(O) == "available" and O["efter"]["reserverade"] == 1, "O: kortet väcktes trots öppen reservation")
krav(ON["B_vantar_pa_las"] and '"lagda": 0' in ON["startvag"] and ON["efter"]["kort"] is None and ON["efter"]["reserverade"] == 1,
     "O utan kort: ett kort lades trots öppen reservation")
krav("väntar på verifierat kontrollprov" in E["reservation_efter_vackning"], "E: reservation efter väckning släpptes igenom")
for namn, r in ut.items():
    krav(status(r, "kort_efter_claim") != "reconcile", namn + ": kortet hamnade i reconcile")
    krav('"allowed": true' in r["grind_syskon"], namn + ": syskonmodellen stängdes")
if fel:
    print("295 samtidighet: FEL\n  " + "\n  ".join(fel), file=sys.stderr); sys.exit(1)
print("295 samtidighet: ok (5 fall)")
