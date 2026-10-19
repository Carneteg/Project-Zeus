"""Hämtning från webben som bara når publika adresser (2026-10-17, efter
ChatGPT:s granskning av fetch_url).

safety_v2.url_blockerad prövar adressen som den är skriven. Här prövas den
adress som anslutningen faktiskt gick till, efter DNS-uppslag, innan någon
begäran skickas: ett publikt namn som pekar på 127.0.0.1, 10.x, fd00::/8 eller
169.254.169.254 nekas, också om svaret ändras mellan uppslagen (DNS-rebinding).
Varje omdirigering prövas på samma sätt, och miljöns proxy används inte, så
att ingen mellanhand på det lokala nätet kan väljas.
"""
import http.client
import urllib.error
import urllib.request

import safety_v2

MAX_OMDIRIGERINGAR = 5


class AdressNekad(urllib.error.URLError):
    pass


def _kontrollera(sock, varden):
    try:
        ip = sock.getpeername()[0]
    except OSError as e:
        raise AdressNekad(f"anslutningen till {varden} gick inte att kontrollera ({e})") from None
    if not safety_v2.ip_tillaten(ip):
        sock.close()
        raise AdressNekad(f"{varden} pekar på en lokal eller privat adress; ingen begäran skickades")


class _HTTP(http.client.HTTPConnection):
    def connect(self):
        super().connect()
        _kontrollera(self.sock, self.host)


class _HTTPS(http.client.HTTPSConnection):
    def connect(self):
        # TCP först, kontrollen, och TLS först därefter (som HTTPSConnection.connect utan tunnel).
        http.client.HTTPConnection.connect(self)
        _kontrollera(self.sock, self.host)
        self.sock = self._context.wrap_socket(self.sock, server_hostname=self.host)


class _HTTPHandler(urllib.request.HTTPHandler):
    def http_open(self, req):
        return self.do_open(_HTTP, req)


class _HTTPSHandler(urllib.request.HTTPSHandler):
    def https_open(self, req):
        return self.do_open(_HTTPS, req, context=self._context)


class _Omdirigering(urllib.request.HTTPRedirectHandler):
    max_redirections = MAX_OMDIRIGERINGAR

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        orsak = safety_v2.url_blockerad(newurl)
        if orsak:
            raise AdressNekad(f"omdirigeringen nekades: {orsak}")
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def oppnare():
    return urllib.request.build_opener(urllib.request.ProxyHandler({}), _HTTPHandler, _HTTPSHandler, _Omdirigering)


def urlopen(req, timeout=20):
    """Som urllib.request.urlopen, men bara till publika adresser."""
    url = req.full_url if isinstance(req, urllib.request.Request) else str(req)
    orsak = safety_v2.url_blockerad(url)
    if orsak:
        raise AdressNekad(orsak)
    return oppnare().open(req, timeout=timeout)
