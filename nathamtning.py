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
import re
import urllib.error
import urllib.parse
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


_PATH_SAFE = "/%:@!$&'()*+,;=-._~"
_QUERY_SAFE = "=&?/%:+,;@!$'()*-._~"
_UNRESERVED = frozenset(
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
)
_PERCENT_ESCAPE = re.compile(r"%([0-9A-Fa-f]{2})")


def _koda_del(value, safe):
    quoted = urllib.parse.quote(value, safe=safe)

    def canonical(match):
        char = chr(int(match.group(1), 16))
        return char if char in _UNRESERVED else "%" + match.group(1).upper()

    return _PERCENT_ESCAPE.sub(canonical, quoted)


def koda_url(url):
    """Return the canonical ASCII URL used as the actual request target."""
    delar = urllib.parse.urlsplit(str(url))
    vard = delar.hostname
    if vard:
        vard = vard.encode("idna").decode("ascii").lower()
        if ":" in vard:
            vard = f"[{vard}]"
        anvandare = ""
        if delar.username is not None:
            anvandare = urllib.parse.quote(delar.username, safe="")
            if delar.password is not None:
                anvandare += ":" + urllib.parse.quote(delar.password, safe="")
            anvandare += "@"
        port = f":{delar.port}" if delar.port is not None else ""
        natplats = anvandare + vard + port
    else:
        natplats = delar.netloc
    return urllib.parse.urlunsplit((
        delar.scheme,
        natplats,
        _koda_del(delar.path, _PATH_SAFE),
        _koda_del(delar.query, _QUERY_SAFE),
        _koda_del(delar.fragment, _QUERY_SAFE),
    ))


def _koda_begaran(req):
    if not isinstance(req, urllib.request.Request):
        return koda_url(req)
    kodad = koda_url(req.full_url)
    if kodad == req.full_url:
        return req
    return urllib.request.Request(
        kodad,
        data=req.data,
        headers=dict(req.header_items()),
        origin_req_host=req.origin_req_host,
        unverifiable=req.unverifiable,
        method=req.get_method(),
    )


class _Omdirigering(urllib.request.HTTPRedirectHandler):
    max_redirections = MAX_OMDIRIGERINGAR

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        orsak = safety_v2.url_blockerad(newurl)
        if orsak:
            raise AdressNekad(f"omdirigeringen nekades: {orsak}")
        return super().redirect_request(
            req, fp, code, msg, headers, koda_url(newurl)
        )


def oppnare():
    return urllib.request.build_opener(urllib.request.ProxyHandler({}), _HTTPHandler, _HTTPSHandler, _Omdirigering)


def urlopen(req, timeout=20):
    """Som urllib.request.urlopen, men bara till publika adresser."""
    url = req.full_url if isinstance(req, urllib.request.Request) else str(req)
    orsak = safety_v2.url_blockerad(url)
    if orsak:
        raise AdressNekad(orsak)
    return oppnare().open(_koda_begaran(req), timeout=timeout)
