"""514: provaren (cloud/provare.py). Modellen och webbläsaren är attrapper; barnprocessen provas med riktig Chrome."""
import http.server
import importlib.util
import json
import sys
import threading
import time
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from cloud import bevis as bv  # noqa: E402
from cloud import projektbygge as pb  # noqa: E402
from cloud import provare as pvm  # noqa: E402

URL = 'https://zeus-bokning.vercel.app'
ORDER = {'order_id': 'o', 'del_nr': 1, 'forsok': 0, 'titel': 'Boka', 'mal': 'Besökaren bokar en tid.',
         'klart_nar': ['Besökaren kan boka en tid och ser den i listan']}
UNDERLAG = {'hela': False, 'delar': [{'nr': 1, 'titel': 'Boka', 'klart_nar': ORDER['klart_nar']}]}
LAGE = {'ok': True, 'status': 200, 'sokvag': '/', 'titel': 'Boka', 'text': 'Boka tid', 'falt': ['"Namn" (text) = ""'],
        'knappar': ['"Boka"'], 'lankar': []}
FYLL = {'gor': 'fyll_i', 'mal': 'Namn', 'varde': 'Zeus prov {unik}'}
LANG = {'gor': 'fyll_i', 'mal': 'Namn', 'varde': 'a', 'upprepa': pvm.LANGT}
BOKA = {'gor': 'klicka', 'mal': 'Boka'}
DUBBEL = {**BOKA, 'ganger': 2}
AVBRYT = {'gor': 'avbryt', 'mal': 'Boka', 'hur': 'ladda_om'}
ALLT = [FYLL, BOKA, LANG, BOKA, AVBRYT, DUBBEL]
FEL = {'del': 'tva_ganger', 'rubrik': 'Ett dubbelklick på Boka ger två bokningar.', 'grund': 'dubblett',
       'forvantat': 'En bokning i listan.', 'hande': 'Två likadana rader i listan.', 'steg': [FYLL, DUBBEL],
       'bevis': {'typ': 'syns', 'text': 'Zeus prov {unik}', 'antal': 2}}


def rader(**resultat):
    return [{'del': d, 'resultat': resultat.get(d, 'gick'), 'gjort': 'Provade delen.', 'visade': 'Det gick bra.'}
            for d in pvm.PROVDELAR]


def anrop(namn, i, **inp):
    return {'type': 'tool_use', 'id': f't{i}', 'name': namn, 'input': inp}


def gor(*steg):
    return [anrop('handling', i, **s) for i, s in enumerate(steg)]


def dom(fel=(), **resultat):
    return [anrop('utlatande', 0, prov=rader(**resultat, **{f['del']: 'fel' for f in fel}), fel=list(fel))]


class Klient:
    """Svarar i tur och ordning. Ett svar som är ett undantag kastas."""

    def __init__(self, *svar, kostnad=0.02, modell=None):
        self.svar, self.kostnad, self.modell = list(svar), kostnad, modell
        self.total_sek, self.modeller, self.calls, self.anrop = 1.0, {'anthropic/fore'}, 3, []

    def create(self, **req):
        self.anrop.append(json.loads(json.dumps(req)))
        self.total_sek += self.kostnad
        svar = self.svar.pop(0) if len(self.svar) > 1 else self.svar[0]
        if isinstance(svar, Exception):
            raise svar
        self.modeller.add(self.modell or req['las_familjer'][0] + '/m')
        return {'content': svar, 'stop_reason': 'tool_use'}


class Sida:
    """En bokningssida. dubbel: ett dubbelklick sparar två rader. bara_forst: felet syns bara i den första webbläsaren."""

    def __init__(self, dubbel=False, bara_forst=False, start=None, krasch=False):
        self.dubbel, self.bara_forst, self.start, self.krasch = dubbel, bara_forst, start, krasch
        self.nya, self.stangd, self.steg = [], 0, []

    def __call__(self, url, binar, ua):
        self.oppnad = (url, binar, ua)
        return self

    def ny(self, unik):
        self.nya.append(unik)
        self.unik, self.namn, self.lista = unik, '', []
        return dict(self.start or LAGE)

    def gor(self, s):
        if self.krasch:
            raise pvm.WebblasarFel('webbläsaren stannade')
        self.steg.append(s)
        if s['gor'] == 'fyll_i':
            self.namn = (s['varde'] * s.get('upprepa', 1)).replace(pvm.UNIK, self.unik)
        elif s['gor'] == 'klicka':
            trasig = self.dubbel and not (self.bara_forst and len(self.nya) > 1)
            self.lista += [self.namn] * (s.get('ganger', 1) if trasig else 1)
        return {**LAGE, 'text': '\n'.join(['Boka tid'] + self.lista)}

    def starta_om(self):
        self.omstarter = getattr(self, 'omstarter', 0) + 1

    def stang(self):
        self.stangd += 1


def prova(klient, sida, familjer=('openai',), **kw):
    return pvm.prova(ORDER, UNDERLAG, klient, list(familjer), URL, webblasare=sida, sleep=lambda s: None,
                     **{'binar': '/chrome', 'run_id': 77, **kw})


class Steg(unittest.TestCase):
    def test_giltiga_steg_behaller_bara_kanda_falt(self):
        self.assertEqual(pvm.ett_steg({**FYLL, 'hur': 'x', 'annat': 1}), (FYLL, None))
        self.assertEqual(pvm.ett_steg({'gor': 'ladda_om', 'mal': 'x'}), ({'gor': 'ladda_om'}, None))
        for s in ALLT + [{'gor': 'ga_till', 'mal': '/boka?dag=1'}, {'gor': 'tangent', 'mal': 'Enter'}]:
            self.assertEqual(pvm.ett_steg(s), (s, None))

    def test_ogiltiga_steg_nekas(self):
        for s in (None, {'gor': 'kor_js', 'mal': 'x'}, {'gor': 'klicka'}, {'gor': 'ga_till', 'mal': 'https://annan.se/'},
                  {'gor': 'ga_till', 'mal': '//annan.se'}, {'gor': 'tangent', 'mal': 'F12'}, {'gor': 'fyll_i', 'mal': 'Namn'},
                  {**BOKA, 'ganger': 4}, {**BOKA, 'ganger': True}, {'gor': 'avbryt', 'mal': 'Boka'},
                  {**LANG, 'varde': 'ab', 'upprepa': pvm.MAX_VARDE}):
            self.assertIsNone(pvm.ett_steg(s)[0], s)

    def test_platshallaren_med_versaler_byts_ocksa(self):
        self.assertEqual(pvm.ett_steg({**FYLL, 'varde': 'Zeus prov {UNIK}'}), (FYLL, None))
        self.assertEqual(pvm.ett_steg({**BOKA, 'mal': 'Ta bort {Unik}'})[0]['mal'], 'Ta bort {unik}')
        fel = {**FEL, 'bevis': {**FEL['bevis'], 'text': 'Zeus prov {UNIK}'}}
        _, tolkade, orsak = pvm.tolka_utlatande(dom([fel])[0]['input'], 'krav')
        self.assertEqual((orsak, tolkade[0]['bevis']['text']), (None, 'Zeus prov {unik}'))

    def test_epost_bara_till_exempeldomanen(self):
        self.assertIsNone(pvm.ett_steg({**FYLL, 'varde': 'a@gmail.com'})[0])
        self.assertIsNone(pvm.ett_steg({**FYLL, 'varde': 'a@example.com.se'})[0])
        self.assertIsNotNone(pvm.ett_steg({**FYLL, 'varde': 'zeus{unik}@example.com'})[0])

    def test_bevis(self):
        l = {'text': 'Zeus  prov zp1\nzeus prov ZP1', 'serverfel': [], 'skriptfel': ['x']}
        self.assertTrue(pvm.bevisat(FEL['bevis'], l, 'zp1'))
        self.assertFalse(pvm.bevisat(FEL['bevis'], l, 'zp2'))
        self.assertTrue(pvm.bevisat({'typ': 'syns_inte', 'text': 'Tack'}, l, 'zp1'))
        self.assertFalse(pvm.bevisat({'typ': 'serverfel', 'text': ''}, l, 'zp1'))
        self.assertTrue(pvm.bevisat({'typ': 'skriptfel', 'text': ''}, l, 'zp1'))


class Utlatandet(unittest.TestCase):
    def saknas(self, steg, **resultat):
        return pvm.saknade_handlingar([({'gor': 'ga_till', 'mal': '/'}, LAGE)] + [(s, LAGE) for s in steg], rader(**resultat))

    def test_gick_kraver_att_handlingen_gjordes(self):
        self.assertEqual(self.saknas(ALLT), [])
        ut = ' '.join(self.saknas([FYLL, BOKA]))
        for d in ('konstiga_varden', 'avbrott', 'tva_ganger'):
            self.assertIn(d, ut)
        self.assertIn('inte skickats in', ' '.join(self.saknas([FYLL, DUBBEL, AVBRYT, LANG])))
        self.assertEqual(self.saknas([LANG, BOKA, BOKA, {'gor': 'ladda_om'}]), [])

    def test_misslyckade_handlingar_raknas_inte(self):
        logg = [(s, {**LAGE, 'ok': False}) for s in ALLT]
        self.assertEqual(len(pvm.saknade_handlingar(logg, rader())), 4)

    def test_ej_tillampligt_bara_pa_en_sida_utan_falt_och_knappar(self):
        ej = {d: 'ej_tillampligt' for d in ('konstiga_varden', 'avbrott', 'tva_ganger')}
        self.assertEqual(len(self.saknas([], **ej)), 4)
        tom = [({'gor': 'ga_till', 'mal': '/'}, {**LAGE, 'falt': [], 'knappar': []})]
        self.assertEqual(pvm.saknade_handlingar(tom, rader(**ej)), [])
        # En startsida med bara länkar: undersidorna ska ha öppnats, och minst en handling ska ha gjorts.
        lankar = [(pvm.START, {**tom[0][1], 'egna': ['/boka']})]
        brist = ' '.join(pvm.saknade_handlingar(lankar, rader(**ej)))
        self.assertIn('ingenting har gjorts', brist)
        self.assertIn('/boka', brist)
        self.assertEqual(pvm.saknade_handlingar(lankar + [({'gor': 'klicka', 'mal': 'Boka'},
                                                         {**tom[0][1], 'sokvag': '/boka?a=1'})], rader(**ej)), [])
        self.assertEqual(len(pvm.saknade_handlingar(tom, rader(**ej, krav='ej_tillampligt'))), 1)

    def test_omdirigerad_lank_raknas_som_oppnad(self):
        ej = {d: 'ej_tillampligt' for d in ('konstiga_varden', 'avbrott', 'tva_ganger')}
        tom = {**LAGE, 'falt': [], 'knappar': [], 'egna': ['/om.html', '/kop']}
        logg = [(pvm.START, tom), ({'gor': 'klicka', 'mal': 'Om'}, {**tom, 'sokvag': '/om', 'oppnade': ['/om.html']})]
        self.assertIn('/kop', ' '.join(pvm.saknade_handlingar(logg, rader(**ej))))
        logg.append(({'gor': 'klicka', 'mal': 'Köp'}, {**tom, 'oppnade': ['/kop'], 'utlankar': ['https://kassa.example/']}))
        self.assertEqual(pvm.saknade_handlingar(logg, rader(**ej)), [])

    def test_grund_kravs_och_kravet_citeras_ordagrant(self):
        krav = pvm.kravtext(ORDER, UNDERLAG)
        self.assertIsNone(pvm.ogrundat(FEL, krav))
        self.assertIn('grund', pvm.ogrundat({**FEL, 'grund': 'smak'}, krav))
        f = {**FEL, 'grund': 'krav'}
        self.assertIn('citatet', pvm.ogrundat({**f, 'citat': 'Sidan ska vara blå och fin'}, krav))
        self.assertIn('citatet', pvm.ogrundat({**f, 'citat': 'kan'}, krav))
        self.assertIsNone(pvm.ogrundat({**f, 'citat': 'Besökaren kan  boka en tid'}, krav))

    def test_tva_avsiktliga_inskickningar_ar_ingen_dubblett(self):
        self.assertIn('på nytt', pvm.ogrundat({**FEL, 'steg': [FYLL, BOKA, FYLL, BOKA]}, ''))

    def test_beviset_hor_ihop_med_grunden(self):
        krav = 'Besökaren kan boka en tid och ser den i listan. Sidan visar "Tack för din bokning".'
        unik, ladda_om = 'Zeus prov {unik}', {'gor': 'ladda_om'}

        def ok(grund, typ, text='', steg=(FYLL, BOKA), antal=1):
            return pvm.svagt_bevis({'grund': grund, 'steg': list(steg), 'bevis': {'typ': typ, 'text': text, 'antal': antal}}, krav) is None

        for fall in (('krasch', 'serverfel'), ('krav', 'syns', 'Boka tid'), ('krav', 'syns_inte', '1 500 kr'),
                     ('krav', 'syns_inte', 'Tack för din bokning'), ('krav', 'syns_inte', unik),
                     ('tappad_data', 'syns_inte', unik, (FYLL, BOKA, ladda_om)),
                     ('tappad_data', 'syns_inte', unik, (FYLL, {'gor': 'tangent', 'mal': 'Enter'})),
                     ('tappad_data', 'syns_inte', 'a' * 20, (LANG, BOKA)),
                     ('tappad_data', 'syns_inte', unik, (FYLL, ladda_om, FYLL, BOKA)),
                     ('dubblett', 'syns', unik, (FYLL, DUBBEL), 2), ('dubblett', 'syns', 'Summa: 400')):
            self.assertTrue(ok(*fall), fall)
        for fall in (('krasch', 'syns', 'Boka tid'), ('krav', 'syns_inte', 'ser den i listan'),
                     ('krav', 'syns_inte', 'Bokningen är klar'), ('krav', 'syns_inte', 'Tack för bokning nr 3'),
                     ('tappad_data', 'syns_inte', unik, (FYLL, ladda_om)), ('tappad_data', 'syns_inte', unik, (FYLL, AVBRYT)),
                     ('tappad_data', 'syns_inte', unik, (FYLL, ladda_om, BOKA)),
                     ('tappad_data', 'syns_inte', unik, (FYLL, AVBRYT, BOKA)),
                     ('tappad_data', 'syns_inte', unik, (FYLL, {'gor': 'ga_till', 'mal': '/'}, BOKA)),
                     ('dubblett', 'syns', 'Zeus prov'), ('dubblett', 'syns', 'Namn: ' + unik),
                     ('dubblett', 'syns', 'Zeus prov', (FYLL, DUBBEL), 2),
                     ('dubblett', 'syns', unik, (FYLL, {**FYLL, 'mal': 'Hälsning'}, BOKA), 2),
                     ('tappad_data', 'syns_inte', '300'), ('fel_indata', 'syns_inte', unik),
                     ('dubblett', 'syns', unik), ('dubblett', 'syns_inte', unik)):
            self.assertFalse(ok(*fall), fall)

    def test_citattecken_i_ordern(self):
        f = {'grund': 'krav', 'steg': [BOKA], 'bevis': {'typ': 'syns_inte', 'text': 'Tack', 'antal': 1}}
        for a, b in ('""', '\u201d\u201d', '\u201c\u201d', '\xbb\xbb', '\xab\xbb'):
            self.assertIsNone(pvm.svagt_bevis(f, f'Sidan visar {a}Tack{b} efteråt.'))
        self.assertIsNotNone(pvm.svagt_bevis(f, 'Sidan visar Tack efteråt.'))

    def test_tal_jamfors_utan_mellanrum(self):
        b = {'typ': 'syns_inte', 'text': '1500 kr', 'antal': 1}
        self.assertFalse(pvm.bevisat(b, {'text': 'Summa: 1\u00a0500 kr'}, 'x'))
        self.assertTrue(pvm.bevisat(b, {'text': 'Summa: 1 400 kr'}, 'x'))

    def test_formen(self):
        self.assertIsNone(pvm.tolka_utlatande({'prov': rader(), 'fel': []}, '')[2])
        for inp in (None, {'prov': rader()[:3], 'fel': []}, {'prov': rader(krav='fel'), 'fel': []},
                    {'prov': rader(), 'fel': [FEL]}, {'prov': rader(tva_ganger='fel'), 'fel': [FEL] * 4},
                    {'prov': rader(tva_ganger='fel'), 'fel': [{**FEL, 'steg': [BOKA] * 16}]},
                    {'prov': rader(tva_ganger='fel'), 'fel': [{**FEL, 'bevis': {'typ': 'syns', 'text': 'Boka', 'antal': 2}}]}):
            self.assertIsNotNone(pvm.tolka_utlatande(inp, '')[2], inp)

    def test_sista_delen_provar_hela_produkten(self):
        u = {'hela': True, 'delar': [{'nr': 1, 'titel': 'Boka', 'klart_nar': ['a']}, {'nr': 2, 'titel': 'Avboka', 'klart_nar': ['Går att avboka']}]}
        self.assertIn('Går att avboka', pvm.kravtext(ORDER, u))
        self.assertNotIn('Går att avboka', pvm.kravtext(ORDER, {**u, 'hela': False}))


class Provet(unittest.TestCase):
    def test_hel_produkt_godkanns(self):
        sida, k = Sida(), Klient(gor(*ALLT), dom())
        u = prova(k, sida)
        self.assertEqual((u['utfall'], u['modell'], u['varv'], u['kostnad_sek']), ('godkand', 'openai/m', 2, 0.04))
        self.assertIn('Alla handlingar', u['rapport'])
        self.assertEqual((u['fynd'], sida.stangd, sida.oppnad[0]), ([], 1, URL))
        self.assertEqual(k.anrop[0]['las_familjer'], ['openai'])
        self.assertGreaterEqual(k.calls, 1000)  # krockar inte med granskarens nycklar i Växeln

    def test_aterskapat_fel_underkanner_med_stegen(self):
        sida = Sida(dubbel=True)
        u = prova(Klient(gor(*ALLT), dom([FEL])), sida)
        self.assertEqual(u['utfall'], 'underkand')
        self.assertTrue(u['motivering'].startswith(pvm.PREFIX))
        for t in ('Ett dubbelklick på Boka', '2 gånger snabbt', 'Två likadana rader'):
            self.assertIn(t, u['motivering'])
        self.assertLessEqual(len(u['motivering']), 2000)
        self.assertEqual(len(set(sida.nya)), 2)  # ny webbläsare, nytt unikt ord

    def test_fel_som_inte_gar_att_aterskapa_stoppar_inte_men_foljs_upp(self):
        u = prova(Klient(gor(*ALLT), dom([FEL])), Sida(dubbel=True, bara_forst=True))
        self.assertEqual(u['utfall'], 'godkand')
        self.assertEqual([f['typ'] for f in u['fynd']], ['bevis_saknas'])

    def test_saknad_installning_i_driften_ar_ett_hinder(self):
        """Pant 2 januari 2027: ägarsidan svarade 503 för att koden inte var satt, och delen skulle byggas om i onödan."""
        class Oinstalld(Sida):
            status, ord, alltid = ['503 POST /api/inbjudan'], 'Ägarens kod är inte satt', ''

            def ny(self, unik):
                return {**super().ny(unik), 'text': 'Boka tid\n' + self.alltid}

            def gor(self, s):
                svar = super().gor(s)
                text = svar['text'] + '\n' + self.alltid
                return {**svar, **({'text': text + '\n' + self.ord, 'serverfel': self.status} if s['gor'] == 'klicka' else {'text': text})}
        f = {**FEL, 'del': 'krav', 'grund': 'krasch', 'steg': [FYLL, BOKA], 'bevis': {'typ': 'serverfel', 'text': ''}}
        u = prova(Klient(gor(*ALLT), dom([f])), Oinstalld())
        self.assertEqual(u['utfall'], 'hinder')
        self.assertIn('Sidan säger: Ägarens kod är inte satt. Ett nytt bygge hjälper inte förrän', u['motivering'])
        self.assertIn('kunde inte prova hela delen', u['rapport'])
        # Ett annat serverfel, en annan förklaring och ett riktigt fel vid sidan av underkänner som förut.
        for status, ord, alltid in ((['500 POST /api/inbjudan'], Oinstalld.ord, ''), (Oinstalld.status, 'Databasen svarar inte', ''),
                                    ([*Oinstalld.status, '500 GET /api/x'], Oinstalld.ord, ''),
                                    (Oinstalld.status, 'Databasen svarar inte', 'Adressen är inte ifylld')):
            sida = Oinstalld()
            sida.status, sida.ord, sida.alltid = status, ord, alltid
            self.assertEqual(prova(Klient(gor(*ALLT), dom([f])), sida)['utfall'], 'underkand', (status, ord, alltid))
        # Beviset får vara sidans ord om inställningen, men inte någon annan text.
        for text, utfall in (('Ägarens kod är inte satt', 'hinder'), ('Något gick fel', 'underkand')):
            sida = Oinstalld()
            sida.ord = 'Ägarens kod är inte satt. Något gick fel'
            g = {**f, 'grund': 'fel_indata', 'bevis': {'typ': 'syns', 'text': text}}
            self.assertEqual(prova(Klient(gor(*ALLT), dom([g])), sida)['utfall'], utfall, text)
        u = prova(Klient(gor(*ALLT), dom([f, FEL])), Oinstalld(dubbel=True))
        self.assertEqual(u['utfall'], 'underkand')
        self.assertIn('Ett dubbelklick på Boka', u['motivering'])
        self.assertNotIn('inte satt', u['motivering'])

    def test_pahittade_fel_ersatter_inte_handlingarna(self):
        fel = [{**FEL, 'del': d, 'grund': 'fel_indata', 'bevis': {'typ': 'syns', 'text': 'Finns inte'}}
               for d in ('konstiga_varden', 'avbrott', 'tva_ganger')]
        u = prova(Klient(gor(FYLL), dom(fel)), Sida())
        self.assertEqual(u['utfall'], 'hinder')
        self.assertIn('inget värde på minst', u['motivering'])

    def test_text_som_redan_star_pa_startsidan_bevisar_inget(self):
        f = {**FEL, 'grund': 'fel_indata', 'bevis': {'typ': 'syns', 'text': 'Boka tid'}}
        u = prova(Klient(gor(*ALLT), dom([f])), Sida())
        self.assertEqual((u['utfall'], len(u['fynd'])), ('godkand', 1))

    def test_dod_knapp_underkanns_och_nekat_bevis_forsvinner_inte(self):
        order = {**ORDER, 'klart_nar': ['Besökaren fyller i pris och antal och ser rätt totalsumma']}
        f = {**FEL, 'del': 'krav', 'grund': 'krav', 'citat': order['klart_nar'][0], 'steg': [FYLL, {**BOKA, 'mal': 'Räkna ut'}],
             'rubrik': 'Knappen gör ingenting.'}

        def utfall(*svar):
            return pvm.prova(order, UNDERLAG, Klient(gor(*ALLT), *svar), ['openai'], URL, webblasare=Sida(),
                             sleep=lambda s: None, binar='/chrome', run_id=77)
        for bevis in ({'typ': 'syns_inte', 'text': '300'}, {'typ': 'syns', 'text': 'Boka tid'}):
            self.assertEqual(utfall(dom([{**f, 'bevis': bevis}]))['utfall'], 'underkand', bevis)
        svagt = dom([{**f, 'bevis': {'typ': 'syns_inte', 'text': 'Summan visas'}}])
        u = utfall(svagt, dom())
        self.assertEqual((u['utfall'], [x['typ'] for x in u['fynd']]), ('godkand', ['bevis_saknas']))
        self.assertIn('Knappen gör ingenting', u['fynd'][0]['text'])
        u = utfall(svagt, dom([{**f, 'bevis': {'typ': 'syns', 'text': 'Boka tid'}}]))
        self.assertEqual((u['utfall'], u['fynd']), ('underkand', []))

    def test_nekade_fel_foljs_upp_hur_de_an_forsvinner(self):
        tom = Sida()
        tom.gor = lambda s: {**LAGE, 'text': 'Boka tid'}
        kvar = {**FEL, 'grund': 'tappad_data', 'steg': [FYLL, BOKA], 'bevis': {'typ': 'syns', 'text': 'Boka tid'}}
        antal = {**FEL, 'bevis': {'typ': 'syns', 'text': 'Zeus prov', 'antal': 2}}
        svagt = {**kvar, 'bevis': {'typ': 'syns_inte', 'text': 'Bokningen är klar'}}
        citat = {**kvar, 'grund': 'krav', 'citat': 'Sidan ska spara bokningen'}
        for fel, sida in ((kvar, tom), (citat, tom), (antal, Sida(dubbel=True)), (svagt, tom)):
            u = prova(Klient(gor(*ALLT), dom([fel]), dom()), sida)
            self.assertEqual((u['utfall'], len(u['fynd'])), ('godkand', 1), fel)
        # Den första familjen står fast vid ett svagt bevis, nästa ser inget fel.
        u = prova(Klient(gor(*ALLT), *[dom([svagt])] * 4, gor(*ALLT), dom()), Sida(), ('openai', 'google'))
        self.assertEqual((u['utfall'], u['modell'], len(u['fynd'])), ('godkand', 'google/m', 1))

    def test_ny_grund_provas_om(self):
        sida = Sida()
        sida.gor = lambda s: {**LAGE, 'text': 'Boka tid'}
        f = {**FEL, 'del': 'krav', 'grund': 'tappad_data', 'steg': [FYLL, BOKA], 'bevis': {'typ': 'syns', 'text': 'Boka tid'}}
        ny = {**f, 'grund': 'krav', 'citat': 'Besökaren kan boka en tid'}
        self.assertEqual(prova(Klient(gor(*ALLT), dom([f]), dom([ny])), sida)['utfall'], 'underkand')

    def test_ett_svar_far_inte_ta_mer_tid_an_provet_har(self):
        k = Klient(gor(*ALLT), dom())
        prova(k, Sida(), tid_s=200)
        self.assertTrue(10 <= k.svarstid_s <= 200)

    def test_godkant_utan_handlingar_nekas_tills_de_gjorts(self):
        k = Klient(dom(), gor(*ALLT), dom())
        self.assertEqual(prova(k, Sida())['utfall'], 'godkand')
        self.assertIn('nekad', json.dumps(k.anrop[1]['messages'][-1], ensure_ascii=False))
        self.assertEqual(prova(Klient(dom()), Sida())['utfall'], 'hinder')

    def test_utlatande_i_samma_svar_som_handlingar_nekas(self):
        k = Klient(gor(*ALLT) + dom(), dom())
        u = prova(k, Sida())
        self.assertEqual((u['utfall'], u['varv']), ('godkand', 2))

    def test_startsida_med_felkod_underkanns_utan_modell(self):
        k = Klient(dom())
        for status, utfall in ((500, 'underkand'), (404, 'underkand'), (401, 'hinder'), (None, 'hinder')):
            sida = Sida(start={**LAGE, 'ok': status is not None, 'status': status, 'fel': 'tid'})
            self.assertEqual(prova(k, sida)['utfall'], utfall)
            self.assertEqual((len(sida.nya), sida.stangd), (pvm.START_FORSOK, 1))
        self.assertEqual(k.anrop, [])

    def test_nasta_familj_nar_modellen_eller_webblasaren_faller(self):
        k = Klient(pb.ByggFel('växeln HTTP 503'), gor(*ALLT), dom())
        self.assertEqual(prova(k, Sida(), ('openai', 'xiaomi_mimo'))['modell'], 'xiaomi_mimo/m')
        sida = Sida(krasch=True)
        u = prova(Klient(gor(FYLL)), sida, ('openai', 'xiaomi_mimo'))
        self.assertEqual((u['utfall'], sida.stangd), ('hinder', 2))

    def test_fel_modell_raknas_inte(self):
        u = prova(Klient(gor(*ALLT), dom(), modell='anthropic/x'), Sida())
        self.assertEqual(u['utfall'], 'hinder')
        self.assertIn('verifieras', u['motivering'])

    def test_kostnad_tid_och_varv_har_tak(self):
        u = prova(Klient(gor(FYLL), kostnad=0.6), Sida(), tak_sek=1)
        self.assertEqual((u['utfall'], u['kostnad_sek']), ('hinder', 1.2))
        klocka = iter(range(0, 10 ** 6, 100))
        self.assertIn('tiden', prova(Klient(gor(FYLL)), Sida(), now=lambda: next(klocka))['motivering'])
        k = Klient(gor(FYLL), kostnad=0)
        self.assertEqual(prova(k, Sida())['utfall'], 'hinder')
        self.assertEqual(len(k.anrop), pvm.MAX_VARV)

    def test_tiden_galler_aven_handlingar_och_aterskapande(self):
        t = [0]

        class Seg(Sida):
            def gor(self, s):
                t[0] += 40
                return super().gor(s)
        u = prova(Klient(gor(*ALLT), dom([FEL])), Seg(dubbel=True), tid_s=250, now=lambda: t[0])
        self.assertEqual(u['utfall'], 'hinder')  # felet hann inte göras om: varken ja eller nej
        self.assertLessEqual(t[0], 290)
        t[0] = 0
        u = prova(Klient(gor(*ALLT * 5)), Seg(), ('openai', 'xiaomi_mimo'), tid_s=250, now=lambda: t[0])
        self.assertEqual(u['utfall'], 'hinder')
        self.assertLessEqual(t[0], 290)

    def test_sida_som_fastnar_igen_underkanns_annars_hinder(self):
        class Fast(Sida):
            ganger = 9

            def gor(self, s):
                if s == BOKA and self.ganger:
                    self.ganger -= 1
                    raise pvm.SidanFastnade('sidan slutade svara')
                return super().gor(s)
        u = prova(Klient(gor(FYLL, BOKA)), Fast())
        self.assertEqual(u['utfall'], 'underkand')
        self.assertIn('Sidan slutar svara efter: klicka "Boka"', u['motivering'])
        self.assertIn('fyll i "Namn"', u['motivering'])
        sida = Fast()
        sida.ganger = 1
        self.assertEqual(prova(Klient(gor(FYLL, BOKA)), sida)['utfall'], 'hinder')

    def test_startsida_som_fryser_tva_ganger_underkanns(self):
        class Frusen(Sida):
            ganger = 2

            def ny(self, unik):
                if self.ganger:
                    self.ganger -= 1
                    raise pvm.SidanFastnade('sidan slutade svara')
                return super().ny(unik)
        k = Klient(gor(*ALLT), dom())
        u = prova(k, Frusen())
        self.assertEqual((u['utfall'], k.anrop), ('underkand', []))
        self.assertIn('Startsidan slutar svara', u['motivering'])
        sida = Frusen()
        sida.ganger = 1
        self.assertEqual(prova(k, sida)['utfall'], 'godkand')

    def test_fel_som_fryser_sidan_nar_det_gors_om(self):
        class FryserSen(Sida):
            def gor(self, s):
                if len(self.nya) > 1:
                    raise pvm.SidanFastnade('sidan slutade svara')
                return super().gor(s)
        u = prova(Klient(gor(*ALLT), dom([FEL])), FryserSen(dubbel=True))
        self.assertEqual(u['utfall'], 'underkand')
        self.assertIn('Sidan slutar svara när stegen görs om', u['motivering'])

    def test_utan_forutsattningar_blir_det_hinder_utan_kostnad(self):
        k = Klient(dom())
        for kw in ({'binar': None}, {'tid_s': pvm.MIN_TID_S - 1}, {'tak_sek': 0.5}, {'familjer': ()}):
            self.assertEqual(prova(k, Sida(), **kw)['utfall'], 'hinder', kw)
        self.assertEqual(pvm.prova(ORDER, UNDERLAG, k, ['openai'], 'http://127.0.0.1/', binar='x')['utfall'], 'hinder')
        self.assertEqual(k.anrop, [])

    def test_langa_samtal_kortas_men_borjan_och_slutet_star_kvar(self):
        m = [{'role': 'user', 'content': 'krav'}] + [
            {'role': 'user', 'content': [{'type': 'tool_result', 'tool_use_id': 'x', 'content': 'y' * 5000}]} for _ in range(40)]
        pvm._korta(m)
        self.assertEqual(m[0]['content'], 'krav')
        self.assertLess(len(m[5]['content'][0]['content']), 400)
        self.assertEqual(len(m[-1]['content'][0]['content']), 5000)


class Barnprocessen(unittest.TestCase):
    def test_barn_som_inte_startar_lamnas_inte_kvar(self):
        startade = []
        riktig = pvm.subprocess.Popen

        def popen(*a, **kw):
            startade.append(riktig([sys.executable, '-c', 'import time; print("inte json", flush=True); time.sleep(60)'],
                                   **kw))
            return startade[-1]
        with mock.patch.object(pvm.subprocess, 'Popen', popen), self.assertRaises(pvm.WebblasarFel):
            pvm.Webblasare(URL, '/chrome')
        self.assertIsNotNone(startade[0].poll())


SIDA = """<!doctype html><meta charset="utf-8"><title>Boka</title><label for="n">Namn</label><input id="n">
<button id="b">Boka</button><a href="https://annan.example/kassa">Betala</a>
<a href="/ut">Kassan</a><a href="/ut" target="_blank">Ny flik</a><a href="/till-ut">Via</a><button onclick="while(1);">Fastna</button><ul id="l"></ul><script>
b.onclick = () => fetch('/api?n=' + encodeURIComponent(n.value)).then(r => r.ok && l.append(
  Object.assign(document.createElement('li'), {textContent: n.value})));</script>"""


@unittest.skipUnless(importlib.util.find_spec('playwright') and bv.chrome(), 'Playwright och Chrome saknas')
class RiktigChrome(unittest.TestCase):
    def setUp(self):
        self.besok = besok = []
        slapp = threading.Event()

        class H(http.server.BaseHTTPRequestHandler):
            frusen = False

            def do_GET(self):
                besok.append((self.headers['Host'], self.path))
                if self.path in ('/ut', '/till-ut'):
                    self.send_response(303)
                    self.send_header('Location', f'http://localhost:{self.server.server_address[1]}/kassa'
                                     if self.path == '/ut' else '/ut')
                    self.send_header('Content-Length', '0')
                    return self.end_headers()
                api = self.path.startswith('/api')
                if self.path == '/hanger.png':
                    slapp.wait(30)
                    return
                if type(self).frusen == 'tom':
                    self.send_response(500)
                    self.send_header('Content-Length', '0')
                    return self.end_headers()
                if type(self).frusen == 'bild':
                    self.send_response(200)
                    self.send_header('Content-Type', 'text/html')
                    self.end_headers()
                    self.wfile.write(b'<title>Hel</title><button>Boka</button><img src="/hanger.png">')
                    return
                if type(self).frusen:
                    self.send_response(200)
                    self.send_header('Content-Type', 'text/html')
                    self.end_headers()
                    self.wfile.write(b'<title>x</title><script>while(1);</script>')
                    return
                time.sleep(0.2 if api else 0)
                self.send_response(500 if api and len(self.path) > 300 else 200)
                self.send_header('Content-Type', 'text/html')
                self.end_headers()
                try:
                    self.wfile.write(b'' if api else SIDA.encode())
                except OSError:  # webbläsaren avbröt med flit
                    pass

            def log_message(self, *a):
                pass
        s = http.server.ThreadingHTTPServer(('127.0.0.1', 0), H)
        threading.Thread(target=s.serve_forever, daemon=True).start()
        self.addCleanup(s.server_close)
        self.addCleanup(s.shutdown)
        self.addCleanup(slapp.set)
        self.H = H
        self.w = pvm.Webblasare(f'http://127.0.0.1:{s.server_address[1]}', bv.chrome())
        self.addCleanup(self.w.stang)

    def test_barnprocessen_gor_stegen_och_ser_felen(self):
        start = self.w.ny('zp1')
        self.assertEqual((start['ok'], start['status'], start['titel']), (True, 200, 'Boka'))
        self.assertTrue(start['falt'] and start['knappar'])
        self.w.gor(FYLL)
        svar = self.w.gor(DUBBEL)
        self.assertEqual(svar['text'].count('Zeus prov zp1'), 2)
        self.assertTrue(pvm.aterskapa(self.w, FEL, 'zp2')[0])
        self.w.gor(LANG)
        self.assertTrue(self.w.gor(BOKA)['serverfel'])
        self.assertTrue(self.w.gor(AVBRYT)['ok'])
        self.assertFalse(self.w.gor({'gor': 'klicka', 'mal': 'Finns inte'})['ok'])
        ut = self.w.gor({'gor': 'klicka', 'mal': 'Betala'})
        self.assertTrue(ut['utlankar'])
        self.assertEqual(ut['sokvag'], '/')

    def test_omdirigering_till_en_annan_vard_stoppas(self):
        """/ut svarar 303 till en annan värd, som en kassa gör."""
        self.w.ny('zp1')
        for s in ({'gor': 'klicka', 'mal': 'Kassan'}, {'gor': 'ga_till', 'mal': '/ut'}, {'gor': 'klicka', 'mal': 'Via'}):
            svar = self.w.gor(s)
            self.assertEqual((svar['ok'], svar['sokvag'], svar['titel']), (True, '/', 'Boka'), (s, svar['fel']))
            self.assertTrue(svar['utlankar'], s)
            self.assertIn('/till-ut' if s['mal'] == 'Via' else '/ut', svar['oppnade'])
        self.assertEqual([b for b in self.besok if b[0].startswith('localhost')], [])
        # En ny flik kan hinna laddas, men stängs utan att användas; produktens sida är kvar.
        self.assertEqual(self.w.gor({'gor': 'klicka', 'mal': 'Ny flik'})['titel'], 'Boka')
        self.assertTrue(self.w.gor(FYLL)['ok'])

    def test_sida_som_fastnar(self):
        orig = pvm.ANROP_S
        pvm.ANROP_S = 12
        self.addCleanup(setattr, pvm, 'ANROP_S', orig)
        self.w.ny('zp1')
        with self.assertRaises(pvm.SidanFastnade):
            self.w.gor({'gor': 'klicka', 'mal': 'Fastna'})
        self.w.starta_om()
        self.assertTrue(self.w.ny('zp2')['ok'])

    def test_felkod_utan_innehall_ar_ett_svar(self):
        self.H.frusen = 'tom'
        svar = self.w.ny('zp1')
        self.assertEqual((svar['ok'], svar['status']), (True, 500))

    def test_bild_som_aldrig_laddar_klart_stoppar_inte_provet(self):
        self.H.frusen = 'bild'
        self.assertEqual(self.w.ny('zp1')['status'], 200)
        for s in ({'gor': 'ladda_om'}, {'gor': 'avbryt', 'mal': 'Boka', 'hur': 'ladda_om'}, {'gor': 'ga_till', 'mal': '/x'},
                  {'gor': 'tillbaka'}):
            svar = self.w.gor(s)
            self.assertEqual((svar['ok'], svar['titel']), (True, 'Hel'), (s, svar['fel']))

    def test_startsida_som_fryser(self):
        orig = pvm.ANROP_S
        pvm.ANROP_S = 30  # över sidladdningens gräns (20 s), som i drift: frysningen får inte se ut som en utebliven sida
        self.addCleanup(setattr, pvm, 'ANROP_S', orig)
        self.H.frusen = True
        with self.assertRaises(pvm.SidanFastnade):
            self.w.ny('zp1')


if __name__ == '__main__':
    unittest.main()
