"""Skyddsregler på verktygsnivå (migration 203, F36 i "Zeus kravspec – lärdomar från Hercules").

Reglerna kommer från databasen (zeus_byggorder_kontext): fem låsta som gäller alla celler (pengar, externa
meddelanden, publicering, radering och hemlighet i svar) och cellens egna. Varje regel har platser:

  input    ordern innan något byggs
  verktyg  byggarens kommandon (run, install) innan de körs
  output   leveransen (diffen och byggarens sammanfattning) innan något pushas

Utfallet är varna (träffen loggas) eller blockera. Ett blockerat kommando nekas och byggaren får välja en annan väg;
upprepas det stoppas bygget. En blockerad order eller leverans stoppar bygget direkt och ägaren får ett beslut.
Träffen loggas med själva träffen dold, så att en hemlighet aldrig sparas.
"""
import re
import sys

PLATSER = ('input', 'verktyg', 'output')
DOLT = '[dolt]'
UTDRAG = 60


class Regel:
    def __init__(self, d):
        self.id, self.namn, self.utfall = d['id'], str(d['namn']), d['utfall']
        self.plats = tuple(p for p in d.get('plats') or [] if p in PLATSER)
        self.monster = re.compile(d['monster'], re.I)


class Skydd:
    """Kontrollerar text mot reglerna och loggar träffarna. logga(lista med träffar) anropar databasen."""

    def __init__(self, regler, logga):
        if not isinstance(regler, list):
            raise ValueError('skyddsreglerna saknas')
        self.regler, self._logga, self.trasiga = [], logga, []
        for d in regler:
            try:
                self.regler.append(Regel(d))
            except (re.error, KeyError, TypeError):
                # En regel som inte går att tolka här: en blockerande regel får aldrig tyst försvinna.
                self.trasiga.append(str(d.get('namn') if isinstance(d, dict) else d))
        if any(isinstance(d, dict) and d.get('utfall') == 'blockera' and str(d.get('namn')) in self.trasiga for d in regler):
            raise ValueError('en blockerande skyddsregel kunde inte tolkas: ' + ', '.join(self.trasiga))
        self.nekade = 0

    def dolj(self, text):
        for r in self.regler:
            text = r.monster.sub(DOLT, text)
        return text

    def kontrollera(self, plats, text, kalla, *, stopp=False):
        """Returnerar den första blockerande regeln (eller None). Alla träffar loggas."""
        text = text or ''
        brott, block = [], None
        for r in self.regler:
            if plats not in r.plats:
                continue
            m = r.monster.search(text)
            if not m:
                continue
            fore = text[max(0, m.start() - UTDRAG):m.start()]
            efter = text[m.end():m.end() + UTDRAG]
            brott.append({'regel_id': r.id, 'plats': plats, 'kalla': str(kalla)[:200],
                          'utdrag': (self.dolj(fore) + DOLT + self.dolj(efter)).replace('\n', ' ')[:300],
                          'stopp': bool(stopp and r.utfall == 'blockera')})
            if r.utfall == 'blockera' and block is None:
                block = r
        if brott:
            try:
                self._logga(brott)
            except Exception as e:  # noqa: BLE001  loggen får inte släppa igenom en blockering
                print(f'Skyddsträffen kunde inte loggas ({type(e).__name__})', file=sys.stderr)
        return block
