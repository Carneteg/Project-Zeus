"""Run python3 -I -B tests/isolated_1631/run.py from repository root."""
import copy, json, os, sys, tempfile, subprocess
from pathlib import Path
if not __debug__: raise RuntimeError("Assertions required")
ROOT = Path.cwd()
sys.path.insert(0,str(ROOT))
from cloud import qa_matning as qa, kravbevis as kb
def lines(file,a,b):
    return '\n'.join(Path(file).read_text().splitlines()[a-1:b])+'\n'
def migration(n):
    f, = Path('supabase/migrations').glob(str(n)+'_*.sql')
    return f
def run(*args,source='',ok=True):
    p=subprocess.run(args,input=source,text=True,capture_output=True,env=env,timeout=30)
    if ok and p.returncode: raise RuntimeError(p.stderr)
    return p
def sql(source):
    return run('psql','-XAtq','-v','ON_ERROR_STOP=1',source=source).stdout.strip()
def check(name,condition):
    if not condition: raise AssertionError(name)
    print('OK',name)

def setup():
    sql("""
    create role anon; create role authenticated; create role service_role;
    create table zeus_byggplaner(id uuid primary key, project_id uuid, kravversion int, status text);
    create table board_projects(id uuid primary key);
    create table zeus_arende(id uuid primary key);
    create table agent_tasks(id uuid primary key, goal text, status text, payload jsonb);
    create table agent_events(task_id uuid,event_type text,data jsonb);
    create table zeus_projektmandat(project_id uuid, acceptanskriterier jsonb);
    create table zeus_byggorder(id uuid primary key, project_id uuid, plan_id uuid, del_nr int,
      forsok int, kravversion int, titel text, mal text, status text, pr_nummer int, head_sha text,
    """+lines(migration(185),47,47)+"""
      prov jsonb);
    create table zeus_projekt_leveranskvitton(order_id uuid primary key,project_id uuid,
      nyckel text,status text,saknas text[],korning text,mergad_sha text,vercel_status text,adress text,
      projekt_url text,url_registrerad boolean,besok_id uuid,webblasarprov_at timestamptz,
      uppdaterad_at timestamptz,webblasarprov jsonb,pr_nummer int,head_sha text,granskad_sha text,last_commit text,created_at timestamptz default now());
    create function is_admin() returns boolean language sql as $$select false$$;
    create function zeus_request_role() returns text language sql as $$select ''::text$$;
    create function zeus_order_provkrav_400(uuid) returns jsonb language sql as
      $$select prov from zeus_byggorder where id=$1$$;
    create function zeus_roll_svar_415(uuid) returns jsonb language sql as
      $$select payload from agent_tasks where id=$1$$;
    create function zeus_arende_oppna(jsonb) returns uuid language sql as $$select null::uuid$$;
    create function zeus_rollhandelse_kort(text) returns text language sql as $$select $1$$;
    create function zeus_rollhandelse_lagg(uuid,text,text,text,text,text,text,text) returns text
      language sql as $$select 'ok'::text$$;
    create function zeus_roll_vack_415(uuid,text,text,text,text,jsonb,text) returns jsonb language sql as
      $$select jsonb_build_object('project_id',$1,'ref',$6,'prompt',$5,'roll',$7)$$;
    """+lines(migration(400),136,159)+lines(migration(437),77,130)+lines(migration(400),476,486)
        +lines(migration(415),237,285)+lines(migration(415),289,323)
        +lines(migration(415),336,398)+lines(migration(415),401,485)
        +lines(migration(415),488,577)+lines(migration(452),130,139)
        +lines(migration(415),642,647)+migration(541).read_text())
    sql("begin;\n"+Path(__file__).with_name("482.sql").read_text()+"\ncommit;")
    check("541 efter 482",sql("select count(*) from zeus_selftest_qa_bevis_541() where ok")=="3")
    print(sql("select md5(pg_get_functiondef('zeus_qa_rollpaket_415()'::regprocedure))"))

HEAD, MERGE = 'a'*40, 'b'*40
WEB = dict(typ='webbprov', id='rubrik', art='text', varde='Hej')
FLOW = dict(typ='flode', id='sok', steg=[dict(gor='ga_till',mal='/'),dict(gor='vanta',mal='Klar')])
BASE = 'kvitto.webblasarprov.'


def fixture():
    d=qa.fixture()
    rows=[r['text'] for r in d['u']['krav']]+[
        'Spara hela beställningen', 'WEBBPROV: rubrik | text | Hej',
        'FLÖDE: sok | gå till /; vänta på "Klar"', 'Priser / antal [QA fakta.priser >= 3]',
        'Visa '+ 'x'*320+' sista ordet']
    b=d['u']['kvitto']['webblasarprov']
    b.update(gick=True, krav=[dict(typ='sida'),WEB,FLOW],priser=3)
    f=b['fakta']
    f.update(markorer=kb.markorer({},[6,10]),flode={'sok':True},priser=3)
    f['webbprov']['rubrik']=True
    s=d['s']
    for i,path,v in [(6,'markorer.zeus-bevis-k6',kb.VARDE),(7,'webbprov.rubrik',True),
                     (8,'flode.sok',True),(9,'priser',3),(10,'markorer.zeus-bevis-k10',kb.VARDE)]:
        s['krav'].append(dict(id=f'K{i}',utfall='uppfyllt',belagg=BASE+'fakta.'+path,varde=v))
    m={r['id']:dict(rad=t,kalla=r['belagg'],observerat=r['varde'],konflikt=False,
                    sida='/',last=True) for t,r in zip(rows,s['krav'])}
    m['K1']['status_sida']='/'
    for k in ('K6','K10'):
        m[k].update(andrad_provfil=True,hela_raden=True,gront_head=HEAD,head_trad='c'*40,merge_trad='c'*40)
    m['K7']['bestallning']=WEB
    m['K8'].update(bestallning=FLOW,utforda=FLOW['steg'])
    m['K9']['antal']=3
    return copy.deepcopy(dict(rows=rows,b=b,m=m,s=s))


# Every case reaches the real wake function and task-completion trigger.
def case(name,d,expected='nekad',change='', direct=False):
    raw=json.dumps(d,ensure_ascii=False)
    query="""
    begin;
    create temp table input as select $fixture$"""+raw+"""$fixture$::jsonb j,
       gen_random_uuid() pid, gen_random_uuid() oid, gen_random_uuid() tid;
    insert into board_projects select pid from input;
    insert into zeus_byggorder select oid,pid,gen_random_uuid(),2,1,3,'Prov','Syntetiskt prov',
       'godkand',71,repeat('a',40),array(select jsonb_array_elements_text(j->'rows')),
       jsonb_build_object('krav',j#>'{b,krav}') from input;
    insert into zeus_projekt_leveranskvitton select oid,pid,'prov','klar','{}','gick',repeat('b',40),
       'klar','https://fixture.invalid','https://fixture.invalid',true,gen_random_uuid(),now(),now(),
       j->'b',71,repeat('a',40),repeat('a',40),repeat('a',40) from input;
    insert into zeus_byggplaner select plan_id,project_id,kravversion,'godkand' from zeus_byggorder;
    insert into provbindning_482 select oid,tid,to_jsonb(o),to_jsonb(k),o.prov,repeat('b',40),j->'m'
       from input,zeus_byggorder o,zeus_projekt_leveranskvitton k;
    insert into agent_tasks select tid,'[TEXTLÄGE] [KLASS:granska] [ROLL:qa prov]','running',
       zeus_qa_vack_415(oid,'svep')||jsonb_build_object('svar',j->'s') from input;
    """+change
    if direct:
        query+="""
        do $$begin
          perform set_config('zeus.qa_fn','1',true);
          insert into zeus_qa_prov(project_id,order_id,task_id,kvitto_nyckel,kvitto_status,
              kvitto_uppdaterad_at,utfall,krav)
          select pid,oid,tid,'prov','klar',now(),'godkand',j#>'{s,krav}' from input;
        end $$;
        """
    else:
        query+="update agent_tasks set status='completed';"
    query+="""
    select coalesce((select utfall from zeus_qa_prov),
       (select data->>'orsak' from agent_events where event_type='qa_fel')) as resultat,
       (select orsaker from zeus_qa_prov),
       (select payload->>'prompt' like '%sista ordet%' from agent_tasks);
    rollback;
    """
    p=run('psql','-XAtq','-v','ON_ERROR_STOP=1',source=query,ok=False)
    if expected=='ordergrans':
        check(name,p.returncode!=0 and 'zeus_byggorder_klart_nar_check' in p.stderr)
    elif direct:
        check(name,p.returncode!=0 and expected in p.stderr)
    else:
        if p.returncode or p.stdout.split('|')[0]!=expected:
            raise AssertionError((name,p.stdout,p.stderr))
        if name=='blandad':
            check('hela K10 i uppdrag',p.stdout.strip().endswith('|t'))
        check(name+' '+expected,True)


def test():
    setup()
    case('blandad',fixture(),'godkand')

    for i in [3,6]:
        d=fixture()
        t=f'HTML-titel / | Zeus [QA fakta.webbprov.qa_k2 = true]'
        d['rows'][i-1]=t
        d['m'][f'K{i}'].update(rad=t,kalla=BASE+'fakta.webbprov.qa_k2',observerat=True)
        d['s']['krav'][i-1].update(belagg=BASE+'fakta.webbprov.qa_k2',varde=True)
        case(f'K{i} lånar K2',d)
    d=fixture()
    d['rows'][2]=t='HTML-titel / | Zeus [QA fakta.http_status = 200]'
    d['m']['K3'].update(rad=t,kalla=BASE+'fakta.http_status',observerat=200)
    d['s']['krav'][2].update(belagg=BASE+'fakta.http_status',varde=200)
    case('titel som HTTP',d)
    d=fixture()
    d['s']['krav'].pop(2)
    case('saknad K3',d)
    d['s']['krav'].append(d['s']['krav'][1])
    case('dubbel K2 i stället för K3',d)
    d=fixture()
    d['s']['krav'].append(d['s']['krav'][2])
    case('dubbel K3',d)
    d=fixture()
    d['rows'].append('Elfte')
    case('K11',d,'ordergrans')
    for i in range(1,11):
        for key,bad in [('varde',None),('belagg',BASE+'fakta.fel')]:
            d=fixture()
            d['s']['krav'][i-1][key]=bad
            case(f'K{i} fel {key}',d)
    for i in [1,2,3,4,5,7,8,9]:
        d=fixture()
        k=f'K{i}'
        r=d['s']['krav'][i-1]
        m=d['m'][k]
        v={1:404,9:0}.get(i,False)
        f=d['b']['fakta']
        if i==1:
            f['http_status']=v
        elif i==8:
            f.update(flode={'sok':False},flode_orsak={'sok':'Steg 2 saknar Klar'})
            m.update(feltyp='produkt',upprepat=True,steg=2,avvikelse='Steg 2 saknar Klar')
        elif i==9:
            f['priser']=d['b']['priser']=m['antal']=v
        else:
            f['webbprov'][r['belagg'].split('.')[-1]]=v
        m['observerat']=r['varde']=v
        case(k+' falskt ja',d)
        r['utfall']='ej_uppfyllt'
        d['s'].update(utfall='underkand',fel=dict(krav=k,steg=['Öppna sidan','Kontrollera raden'],
                    forvantat=d['rows'][i-1],faktiskt=str(v)+' observerat'))
        case(k+' giltig avvikelse',d,'underkand')
        if i==5:
            f['markorer']['qa-orsak-k5']='motstridig uppgift'
            case('bevara uppmätt negativt K5',d,'underkand')
        d['s']['fel']['krav']='K6'
        case(k+' fel fel.krav',d)
        del d['s']['fel']
        case(k+' utan fel',d)
        unknown(d,i)
        case(k+' dolt fel',d)
        if i==8:
            m['feltyp']='startfel'
            case('ingen webbläsare',d,'ofullstandigt')
        elif i==9:
            del m['antal']
            case('omätt nolla',d,'ofullstandigt')
        elif i==5:
            d['rows'][4]=m['rad']=m['rad'].replace('= true','= false')
            d['s']['krav'][4]=r
            r['utfall']='uppfyllt'
            d['s']['utfall']='godkand'
            del f['markorer']['qa-orsak-k5']
            case('false uppfyller = false',d,'godkand')
            r['varde']=m['observerat']=f['webbprov']['qa_k5']=True
            case('true bryter = false',d)
    for i,attr,bad in [(1,'status_sida','/annat'),(2,'sida','/annan'),(3,'last',False),
                        (6,'gront_head',MERGE),(6,'merge_trad',HEAD),(6,'hela_raden',False),
                        (6,'andrad_provfil',False),(6,'konflikt',True),(7,'last',False),
                        (8,'utforda',FLOW['steg'][:1]),(9,'antal',0),(10,'rad','Visa')]:
        d=fixture()
        d['m'][f'K{i}'][attr]=bad
        case(f'K{i} fel {attr}',d)
    d=fixture()
    f=d['b']['fakta']
    f['markorer']['zeus-bevis-k6']='grön'
    case('fel markörtext',d)
    del f['markorer']['zeus-bevis-k6']
    case('saknad markör',d)
    unknown(d,6)
    case('markör saknas ger okänt',d,'ofullstandigt')
    d['s']['krav'][5]['belagg']='krav[2].text'
    case('lånad bortfallsrad',d)
    d=fixture()
    f=d['b']['fakta']
    f['markorer']['qa-orsak-k3']='upptaget'
    case('orsak stoppar ja',d)
    del f['webbprov']['qa_k3']
    f['markorer'].update(kb.markorer({},[3]))
    f['markorer'].update({f'fyll{i}':'fullt' for i in range(16)})
    f['webbprov']['annan']=True
    assert len(f['markorer'])==20 and len(f['webbprov'])==5
    case('fulla fält och alternativ markör',d)
    unknown(d,3)
    case('fullt redovisas',d,'ofullstandigt')
    del d['s']['krav'][2]['orsak']
    case('orsak saknas',d)
    for label,mod in [('reserverat id',dict(id='qa_k3')),('annan art',dict(art='tal')),
                      ('annan text',dict(varde='Annan'))]:
        d=fixture()
        d['b']['krav'][1].update(mod)
        case(label,d)
    d=fixture()
    d['b']['krav'].append(WEB)
    case('dubbelt id',d)
    d=fixture()
    d['b']['krav'][2]['steg'][1]['mal']='Fel'
    case('annan slutväntan',d)
    d=fixture()
    d['rows'][6]=d['m']['K7']['rad']='WEBBPROV: rubrik | tal | kg'
    d['b']['krav'][1].update(art='tal',varde='kg')
    case('tal och enhet',d,'godkand')
    for field in ["project_id=gen_random_uuid()", "nyckel='ersatt'", "status='vantar'",
                  "uppdaterad_at=now()+interval '1 second'", "mergad_sha=repeat('c',40)",
                  "granskad_sha=repeat('d',40)", "pr_nummer=72"]:
        case('bytt '+field,fixture(),change='update zeus_projekt_leveranskvitton set '+field+';')
    for field in ['plan_id=gen_random_uuid()','kravversion=4','del_nr=3','forsok=2']:
        case('bytt '+field,fixture(),change='update zeus_byggorder set '+field+';')
    case('ersatt plan',fixture(),change="update zeus_byggplaner set status='ersatt';")
    case('nytt försök med senare kvitto',fixture(),change="""
        insert into zeus_byggorder select gen_random_uuid(),project_id,plan_id,del_nr,2,kravversion,
          titel,mal,status,pr_nummer,head_sha,klart_nar,prov from zeus_byggorder;
        insert into zeus_projekt_leveranskvitton(order_id,created_at)
          select id,now()+interval '1 second' from zeus_byggorder where forsok=2;
        """)
    d=fixture()
    d['rows'][8]=d['m']['K9']['rad']='Priser / 3 [QA priser >= 3]'
    d['s']['krav'][8]['belagg']=d['m']['K9']['kalla']=BASE+'priser'
    case('styrkt kopia',d,'godkand')
    d['b']['priser']=4
    case('avvikande kopia',d)
    d=fixture()
    d['b']['gick']=False
    case('ofullbordat sidprov',d)
    d=fixture()
    d['s']['krav'][5].update(utfall='ej_uppfyllt',varde=False)
    d['s'].update(utfall='underkand',fel=dict(krav='K6',steg=['Läs prov'],forvantat='Grönt',faktiskt='Rött'))
    case('markören saknar negativt läge',d)
    case('fel publicerad version',fixture(),change="update provbindning_482 set publicerad=repeat('f',40);")
    case('inaktuell skrivning',fixture(),'482: inaktuellt QA-kvitto',
         "update zeus_projekt_leveranskvitton set nyckel='ny';",True)
    case('fel uppdrag',fixture(),'482: inaktuellt QA-kvitto',
         "update provbindning_482 set task_id=gen_random_uuid();",True)
    d=fixture()
    d['s']['krav'][2]['varde']=False
    case('direkt felaktigt svar',d,'482: QA nekad',direct=True)


def unknown(d,i):
    d['s']['utfall']='ofullstandigt'
    d['s']['krav'][i-1]=dict(id=f'K{i}',utfall='kan_ej_provas',
        belagg=f'krav[{i-1}].text',orsak=f'Mätning för K{i} saknas i kvittot')


if __name__=='__main__':
    with tempfile.TemporaryDirectory(prefix='qa1631-',dir='/tmp') as tmp:
        env=dict(PATH=os.environ['PATH'],LC_ALL='C',PGHOST=tmp,PGDATABASE='zeus_selftest_1631',PGUSER='qa_local',
                 PYTHONDONTWRITEBYTECODE='1',PGCLIENTENCODING='UTF8')
        for binary in ('postgres','initdb','pg_ctl','psql','createdb'):
            version=run(binary,'--version').stdout.strip()
            if ' 16.' not in version:
                raise RuntimeError('PG16 required')
            print(version)
        run('initdb','-D',tmp+'/data','-U','qa_local','-E','UTF8','--locale=C','--auth-local=trust','--auth-host=reject')
        run('pg_ctl','-D',tmp+'/data','-l',tmp+'/server.log','-o',f"-k {tmp} -c listen_addresses='' -F",'-w','start')
        try:
            run('createdb',env['PGDATABASE'])
            test()
        finally:
            run('pg_ctl','-D',tmp+'/data','-m','fast','-w','stop')
    print('Klar. Lokalt kluster borttaget.')
