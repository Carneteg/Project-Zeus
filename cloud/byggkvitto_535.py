"""Spåra den första ordern som växeln besvarar utan att ändra meddelandet."""
import hashlib
import sys

from cloud import projektbygge as pb


class Byggkvitto:
    def __init__(self, klient, order, importkontext, run_id, db, avbruten, *, brief):
        self._brief = brief
        self._klient = klient
        self._order = order
        self._import = importkontext
        self._run_id = run_id
        self._db = db
        self._avbruten = avbruten
        self._forsta = True

    def __getattr__(self, namn):
        return getattr(self._klient, namn)

    def _underlag(self, messages):
        # Matcha hela ordern på rätt plats, aldrig lös text i journal eller historik.
        if len(messages) != 1 or messages[0]['role'] != 'user':
            return None
        block = messages[0]['content']
        if len(block) != 1 or block[0]['type'] != 'text':
            return None
        o = self._order
        start = pb.import_md(self._import) + pb.brief_md(self._brief) + pb.order_md(o)
        if not block[0]['text'].startswith(start):
            return None
        return {'p_korning': o['korning_id'], 'p_run': self._run_id,
                'p_order': o['order_id'], 'p_task': o['task_id'],
                'p_forsok': o['forsok'],
                'p_mal_sha': hashlib.sha256(o['mal'].encode('utf-8')).hexdigest()}

    def create(self, **request):
        if not self._forsta:
            return self._klient.create(**request)
        self._forsta = False
        try:
            underlag = self._underlag(request['messages'])
        except self._avbruten:
            raise
        except Exception:
            underlag = None
        # Ett fel i modellvägen ska gå direkt till ordinarie felhantering.
        svar = self._klient.create(**request)
        if underlag is None or not svar.get('content'):
            return svar
        try:
            self._db.rpc('zeus_byggkvitto_535', underlag)
        except self._avbruten:
            raise
        except Exception:
            # Äldre databas och tillfälliga fel får inte ändra byggresultatet.
            print('535: byggkvittot kunde inte bekräftas', file=sys.stderr)
        return svar
