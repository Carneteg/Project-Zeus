"""514: provarloopen på rökprovets sandlåda, startad för hand (zeus-provarloop-prov.yml).

Kör samma prov som efter en merge (projektpr.Provning → provare.prova) på den senaste godkända rökprovsordern, med riktig
modell genom Växeln. Klassen är koda-liten utan uppdrag, som kravprovets skribent (kravprov.Kodskribent): Växeln släpper bara
fram klassen granska för en order som granskas just nu. Modellen är densamma. provarloop.aktiv läses inte och ändras inte, och ingen order, inget uppdrag och ingen PR ändras.
Projektet är fast: loggen är publik, och bara sandlådan saknar innehåll som inte får stå där."""
import os
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from cloud import kravprov as kpm  # noqa: E402
from cloud import projektbygge as pb  # noqa: E402
from cloud import projektpr as pp  # noqa: E402
from cloud import provare as pvm  # noqa: E402

ROKPROV = 'c0a80343-7f3b-4d2e-9b1a-343000000001'
SLUG = 'rokprov-sandlada'
TAK_SEK = 5.0


def underlag(client):
    """(order, underlag, byggarens leverantör) för rökprovets senaste godkända order."""
    rader = (client.table('zeus_byggorder').select('id,plan_id,del_nr,titel,mal,klart_nar,forsok,task_id,bygg_leverantor')
             .eq('project_id', ROKPROV).eq('status', 'godkand').order('created_at', desc=True).limit(1).execute().data)
    if not rader:
        raise pb.ByggFel('rökprovet har ingen godkänd order')
    o = rader[0]
    planer = client.table('zeus_byggplaner').select('delar').eq('id', o['plan_id']).execute().data
    delar = [{k: d.get(k) for k in ('nr', 'titel', 'klart_nar')} for d in (planer[0]['delar'] if planer else [])]
    return {**o, 'order_id': o['id']}, {'hela': True, 'delar': delar}, o['bygg_leverantor']


def publik(text):
    """Text från sidan, modellen eller Växeln för en publik logg: inga kommandon till GitHub Actions, varken ::x:: i början
    av en rad eller ##[x] mitt i den, och inte Växelns feltext, som kan innehålla belopp."""
    text = re.sub(r'(växeln HTTP \d+ \w*):.*', r'\1', text).replace('##[', '## [')
    return '\n'.join('  | ' + rad for rad in text.splitlines())


def main(env=None, *, make_client=None, make_vaxel=pb.Vaxel, provning=None):
    env = os.environ if env is None else env
    url, key = env['SUPABASE_URL'].strip(), env['SUPABASE_SERVICE_ROLE_KEY'].strip()
    if make_client is None:
        from supabase import create_client
        make_client = lambda: create_client(url, key)  # noqa: E731
    client = make_client()
    db = pp.Databas(client, None)
    order, krav, byggare = underlag(client)
    familjer = [f for f in db.granskarfamiljer() if f != byggare and f == kpm.KODFAMILJ]
    vaxel = make_vaxel(url, key, workspace='projekt', task_id=order['task_id'], klass='koda-liten',
                       prompt_version=pvm.PROMPT_VERSION)
    vaxel.utan_uppdrag = True  # uppdraget är avslutat; provet ska inte räknas på det
    # Provningen drar av kostnaden från orderns tak; resten är provets eget tak.
    kostnad = max(0.0, float(db.installning('bygge.order_max_sek') or 100) - TAK_SEK)
    u = (provning or pp.Provning(db, env))(order, krav, vaxel, familjer, pp.produktionsadress(SLUG), kostnad)
    print(f"Provaren: {u['utfall']}, {u['modell']}, {u['varv']} svar, {u['sekunder']} s, {u['kostnad_sek']:.2f} kr, "
          f"{len(u['fynd'])} obevisade fel")
    print(publik('\n'.join([u['motivering'], u['rapport'] or '', *(f['text'] for f in u['fynd'])])))
    return 1 if u['utfall'] == 'hinder' else 0


if __name__ == '__main__':
    raise SystemExit(pp.kor_publikt(main))
