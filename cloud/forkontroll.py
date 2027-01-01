"""Pröva ordern mot kända krav innan bygget börjar. Rapporterar bara: bygget, ordern och kostnaden ändras aldrig.

Reglerna är provkörningens (scripts/provkor_plan.py, docs/zeus/PROVKORNING.md). Inga modellanrop. Fynden sparas som
händelsen forkontroll på orderns uppdrag, så att de kan jämföras med hur bygget gick.
"""
import json
import sys

from cloud import projektbygge as pb
from scripts import provkor_plan as pp

MAX_FYND = 20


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
    ut = pp.provkor(u, wt, klara=o['klara'], k1_fel=pp.kor_k1,
                    repofiler=[f for f in filer() if f != pb.ORDERFIL])
    # Planen är redan godkänd, och en order som görs om har längre mål än planspärren tillåter.
    return [{k: f[k] for k in ('niva', 'grind', 'text')} for f in ut['fynd']
            if o['del_nr'] in f['delar'] and f['grind'] != 'planspärren']


def rapportera(order, wt, filer, db, k1_krav, avbruten):
    """Spara fynden. Ett fel här får aldrig ändra bygget, bara synas i loggen."""
    try:
        fynd = prova(order, wt, filer, db, k1_krav)
        if fynd is None:
            return
        db.forkontroll_spara(order['task_id'], {
            'order': order['order_id'], 'forsok': order['forsok'], 'antal': len(fynd),
            'stopp': sum(f['niva'] == 'stopp' for f in fynd),
            'fynd': [{**f, 'text': f['text'][:500]} for f in fynd[:MAX_FYND]]})
        # Jobbloggen är publik: bara antal.
        print('Förkontroll: ' + json.dumps({n: sum(f['niva'] == n for f in fynd) for n in pp.NIVAER}), file=sys.stderr)
    except avbruten:
        raise
    except Exception as e:  # noqa: BLE001
        print(f'Förkontrollen kunde inte göras ({type(e).__name__})', file=sys.stderr)
