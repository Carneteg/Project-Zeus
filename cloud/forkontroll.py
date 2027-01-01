"""Pröva ordern mot kända krav innan bygget börjar. Rapporterar bara: bygget, ordern och kostnaden ändras aldrig.

Reglerna är provkörningens (scripts/provkor_plan.py, docs/zeus/PROVKORNING.md). Inga modellanrop. De körs i en egen process
utan nycklar och med tidsgräns, så att en hängande sida inte äter byggets tid och ett avbrott av jobbet aldrig fastnar i
reglernas felhantering. Fynden sparas som händelsen forkontroll på orderns uppdrag, så att de kan jämföras med hur bygget
gick.
"""
import json
import os
from pathlib import Path
import signal
import subprocess
import sys

ROT = Path(__file__).resolve().parents[1]
if str(ROT) not in sys.path:
    sys.path.insert(0, str(ROT))

from cloud import projektbygge as pb  # noqa: E402

MAX_FYND = 20
TID_S = 60


def kor(indata, tid_s=TID_S):
    """Reglerna i en egen process. Kastar vid fel eller för lång tid; processen och dess webbläsare stoppas alltid."""
    env = {k: os.environ[k] for k in ('PATH', 'HOME', 'LANG', 'PYTHONPATH') if k in os.environ}
    with subprocess.Popen([sys.executable, str(Path(__file__).resolve())], cwd=ROT, env=env, text=True, encoding='utf-8',
                          stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                          start_new_session=True) as p:
        try:
            ut, _ = p.communicate(json.dumps(indata), timeout=tid_s)
        finally:
            try:
                os.killpg(p.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
    if p.returncode:
        raise RuntimeError('reglerna kunde inte köras')
    return json.loads(ut)


def prova(order, wt, filer, db, k1_krav):
    """Fynden för orderns egen del. filer() ger basens filer och k1_krav() publiceringsgrindens krav."""
    o = db.forkontroll_underlag(order['order_id'])
    if o is None:
        return None
    delar = [dict(d) for d in o['delar'] if isinstance(d, dict)]
    for d in delar:
        if d.get('nr') == o['del_nr']:
            # Ordern som den lades, utan den historik som läggs till i byggarens uppdrag.
            d.update(titel=o['titel'], mal=o['mal'], klart_nar=o['klart_nar'], sokvagar=o['sokvagar'])
    u = {'plan': {'id': o['plan_id'], 'delar': delar}, 'projekt': {'slug': order['slug'], 'k1': k1_krav()}}
    # Orderns fil och Zeus spår hör inte till projektets kod. Kravproven körs av bygget självt (435).
    fynd = kor({'u': u, 'repo': str(wt), 'klara': o['klara'], 'filer': [f for f in filer() if f != pb.ORDERFIL]})
    # Planen är redan godkänd, och en order som görs om har längre mål än planspärren tillåter.
    return [{k: f[k] for k in ('niva', 'grind', 'text')} for f in fynd
            if o['del_nr'] in f['delar'] and f['grind'] != 'planspärren']


def rapportera(order, wt, filer, db, k1_krav, avbruten):
    """Spara fynden. Ett fel här får aldrig ändra bygget, bara synas i loggen."""
    try:
        fynd = prova(order, wt, filer, db, k1_krav)
        if fynd is None:
            return
        per_niva = {n: sum(f['niva'] == n for f in fynd) for n in ('stopp', 'slut', 'risk', 'info')}
        db.forkontroll_spara(order['task_id'], {
            'order': order['order_id'], 'forsok': order['forsok'], 'antal': len(fynd), 'stopp': per_niva['stopp'],
            'fynd': [{**f, 'text': f['text'][:500]} for f in fynd[:MAX_FYND]]})
        # Jobbloggen är publik: bara antal.
        print('Förkontroll: ' + json.dumps(per_niva), file=sys.stderr)
    except avbruten:
        raise
    except Exception as e:  # noqa: BLE001
        print(f'Förkontrollen kunde inte göras ({type(e).__name__})', file=sys.stderr)


def main():
    from scripts import provkor_plan as pp
    i = json.load(sys.stdin)
    ut = pp.provkor(i['u'], i['repo'], klara=i['klara'], repofiler=i['filer'])
    json.dump(ut['fynd'], sys.stdout)


if __name__ == '__main__':
    main()
