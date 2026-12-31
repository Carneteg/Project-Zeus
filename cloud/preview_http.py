"""Bounded, read-only Vercel observer for verify_ready; no deployment writes.

Bindings come from trusted deployment configuration, never the bundle/page.
Only canonical immutable Vercel deployment URLs are supported in this version.
"""
import http.client
import ipaddress
import json
import re
import socket
import ssl
import subprocess
import sys
import time
from urllib.parse import urlencode, urlsplit

from cloud.preview_flow import _allowed_url, PreviewConfigurationError
from cloud.publish_flow import PublicationPending
from cloud.publish_validate import _json


_DENIED_IPV6_TRANSLATION_PREFIXES = (
    ipaddress.ip_network('::/96'),
    ipaddress.ip_network('64:ff9b::/96'),
    ipaddress.ip_network('64:ff9b:1::/48'),
)

# Some GitHub-hosted runners send api.github.com through GitHub's own forwarder on the runner itself ("outbound-proxy",
# measured 2026-12-26 on 3 of 24 runners, in several regions). It passes TLS through, so the certificate is still
# checked against the real host name. Only this host and only this one address; every other local answer is denied.
_RUNNER_FORWARDER = {'api.github.com': ['127.0.0.2']}


def _global_unicast(address):
    # is_global also includes multicast; zone IDs select a local interface.
    if not isinstance(address, str) or '%' in address:
        return False
    parsed = ipaddress.ip_address(address)
    # Translation prefixes can route an apparently global IPv6 address to an
    # embedded private/link-local IPv4 target. Preview transport never needs
    # legacy IPv4-compatible IPv6 or NAT64, so reject all three prefixes.
    if parsed.version == 6 and any(
            parsed in network for network in _DENIED_IPV6_TRANSLATION_PREFIXES):
        return False
    mapped = parsed.ipv4_mapped if parsed.version == 6 else None
    if mapped is not None:
        return mapped.is_global and not mapped.is_multicast
    return (parsed.is_global and not parsed.is_multicast
            and not parsed.is_reserved
            and not (parsed.version == 6 and parsed.is_site_local))


def public_addresses(host):
    # DNS gets its own killable process: socket timeouts do not bound getaddrinfo.
    program = ('import socket,json,sys; print(json.dumps(sorted(set('
               'x[4][0] for x in socket.getaddrinfo(sys.argv[1],443,type=socket.SOCK_STREAM)))))')
    try:
        out = subprocess.run([sys.executable, '-I', '-c', program, host],
                             capture_output=True, timeout=5, env={}, check=True)
        addresses = json.loads(out.stdout)
        if (not isinstance(addresses, list) or not 0 < len(addresses) <= 32
                or not (all(_global_unicast(a) for a in addresses)
                        or addresses == _RUNNER_FORWARDER.get(host))):
            raise ValueError()
        return addresses
    except Exception:
        raise PublicationPending('Preview DNS unavailable or denied') from None


class ResponseTooLarge(PublicationPending):
    """Fixed transport classification, containing no remote data."""
    def __init__(self):
        super().__init__('Preview HTTP response unavailable or denied')


class ResponseTimeout(PublicationPending):
    def __init__(self):
        super().__init__('Preview HTTP response unavailable or denied')


class _PinnedTLS(http.client.HTTPSConnection):
    def __init__(self, host, address):
        super().__init__(host, timeout=10, context=ssl.create_default_context())
        self.address = address

    def connect(self):
        # Never resolve host a second time; TLS still verifies its original name.
        raw = socket.create_connection((self.address, 443), timeout=self.timeout)
        try:
            self.sock = self._context.wrap_socket(raw, server_hostname=self.host)
        except Exception:
            raw.close()
            raise


def bounded_request(host, path, headers, maximum, *, method='GET', body=None):
    return _bounded_request(host, path, headers, maximum, method=method, body=body,
                            methods=('GET', 'POST'))


def bounded_infrastructure_request(host, path, headers, maximum, *, method='GET', body=None):
    """Only bootstrap README PUT and non-force product main ref PATCH are added."""
    if method == 'PUT':
        # 186: also the create-only project marker in a project's own repository (never Carneteg).
        own = isinstance(path, str) and re.fullmatch(
            r'/repos/([A-Za-z0-9][A-Za-z0-9-]{0,38})/[a-z0-9][a-z0-9-]{1,28}[a-z0-9]/contents/ZEUS-PROJECT\.json', path)
        if (host != 'api.github.com' or not isinstance(path, str) or not (re.fullmatch(
                r'/repos/Carneteg/zeus-produkter/contents/README\.md', path)
                or (own and own.group(1).lower() != 'carneteg'))):
            raise PublicationPending('Infrastructure HTTP operation denied')
        return _bounded_request(host, path, headers, maximum, method=method, body=body,
                                methods=('PUT',))
    if method == 'PATCH':
        try:
            payload=_json(body,1024)
            # Steg 3: också main i ett projekts eget repo (projektmallen), aldrig Carneteg.
            own=re.fullmatch(r'/repos/([A-Za-z0-9][A-Za-z0-9-]{0,38})/[a-z0-9][a-z0-9-]{1,28}[a-z0-9]/git/refs/heads/main', path or '')
            if (host!='api.github.com' or not (path=='/repos/Carneteg/zeus-produkter/git/refs/heads/main'
                    or (own and own.group(1).lower()!='carneteg'))
                    or set(payload)!={'sha','force'} or payload['force'] is not False
                    or not isinstance(payload['sha'],str) or not re.fullmatch('[0-9a-f]{40}',payload['sha'])):
                raise ValueError()
        except Exception:
            raise PublicationPending('Infrastructure HTTP operation denied') from None
        return _bounded_request(host,path,headers,maximum,method=method,body=body,methods=('PATCH',))
    return bounded_request(host, path, headers, maximum, method=method, body=body)


def _bounded_request(host, path, headers, maximum, *, method, body, methods, browser_headers=False):
    """No redirects, proxies, cookies, decompression or automatic retries."""
    connection = None
    try:
        addresses = public_addresses(host)
        connection = _PinnedTLS(host, addresses[0])
        if method not in methods or (body is not None and (not isinstance(body, bytes) or len(body) > 64000)):
            raise ValueError()
        connection.request(method, path, body=body, headers={**headers, 'Accept-Encoding': 'identity',
                                               'Connection': 'close'})
        response = connection.getresponse()
        if response.getheader('Content-Encoding', 'identity') != 'identity':
            raise ValueError()
        size = response.getheader('Content-Length')
        if size is not None and not size.isdigit():
            raise ValueError()
        if size is not None and int(size) > maximum:
            raise ResponseTooLarge()
        deadline = time.monotonic() + 15
        chunks = bytearray()
        while len(chunks) <= maximum:
            if time.monotonic() >= deadline:
                raise TimeoutError()
            chunk = response.read1(min(16384, maximum + 1 - len(chunks)))
            if not chunk:
                break
            chunks.extend(chunk)
        if len(chunks) > maximum:
            raise ResponseTooLarge()
        if size is not None and len(chunks) != int(size):
            raise ValueError()
        if browser_headers:
            # Preserve browser policy on read-only replay. No upstream cookie values are needed.
            allowed = ('content-type', 'content-security-policy', 'access-control-allow-origin',
                       'access-control-allow-credentials', 'x-content-type-options', 'referrer-policy', 'permissions-policy',
                       'cross-origin-opener-policy', 'cross-origin-embedder-policy', 'cross-origin-resource-policy')
            policy = {k: response.getheader(k) for k in allowed if response.getheader(k) is not None}
            return response.status, bytes(chunks), policy, response.getheader('set-cookie') is not None
        return response.status, bytes(chunks)
    except ResponseTooLarge:
        raise
    except TimeoutError:
        raise ResponseTimeout() from None
    except Exception:
        raise PublicationPending('Preview HTTP response unavailable or denied') from None
    finally:
        if connection is not None:
            connection.close()


def bounded_get(host, path, headers, maximum):
    return bounded_request(host, path, headers, maximum)


def bounded_browser_get(host, path, headers, maximum):
    """GET without redirects; retain browser security headers and the presence of Set-Cookie."""
    return _bounded_request(host, path, headers, maximum, method='GET', body=None, methods=('GET',),
                            browser_headers=True)


class VercelObserver:
    def __init__(self, *, token, team_id, bindings, get=bounded_get):
        # bindings: exact canonical URL -> trusted immutable deployment ID.
        if (not isinstance(token, str) or not token or len(token) > 4096
                or any(ord(c) <= 32 or ord(c) >= 127 for c in token)
                or not isinstance(team_id, str)
                or not re.fullmatch(r'team_[A-Za-z0-9]+', team_id)
                or not isinstance(bindings, dict) or not bindings):
            raise PreviewConfigurationError('Vercel observer configuration missing or invalid')
        for url, deployment in bindings.items():
            host = urlsplit(url).hostname if isinstance(url, str) else None
            if (not host or not _allowed_url(url, [host])
                    or not host.endswith('.vercel.app')
                    or url != 'https://' + host
                    or not isinstance(deployment, str)
                    or not re.fullmatch(r'dpl_[A-Za-z0-9]+', deployment)):
                raise PreviewConfigurationError('Vercel deployment binding invalid')
        self._token = token
        self._team = team_id
        self._bindings = dict(bindings)
        self._get = get

    def __call__(self, url):
        deployment = self._bindings.get(url)
        if deployment is None:
            raise PreviewConfigurationError('Trusted deployment binding unavailable')
        try:
            path = '/v13/deployments/' + deployment + '?' + urlencode({
                'teamId': self._team, 'withGitRepoInfo': 'true'})
            status, body = self._get('api.vercel.com', path,
                                     {'Authorization': 'Bearer ' + self._token,
                                      'Accept': 'application/json'}, 512000)
            if status in (401, 403):
                raise PreviewConfigurationError('Vercel observer access unavailable')
            if status != 200:
                raise ValueError()
            metadata = _json(body, 512000)
            host = urlsplit(url).hostname
            project = metadata.get('projectId')
            source = metadata.get('gitSource')
            commit = source.get('sha') if isinstance(source, dict) else None
            if (metadata.get('id') != deployment or metadata.get('url') != host
                    or metadata.get('readyState') != 'READY'
                    or not isinstance(project, str)
                    or not re.fullmatch(r'prj_[A-Za-z0-9]+', project)
                    or not isinstance(commit, str)
                    or not re.fullmatch(r'[0-9a-f]{40}', commit)):
                raise ValueError()
            # No Vercel token, cookie or other authentication reaches the product.
            page_status, _ = self._get(host, '/', {'Accept': 'text/html'}, 1000000)
            return {'source': 'vercel_metadata', 'project_id': project,
                    'commit': commit, 'url': url, 'http_status': page_status}
        except PreviewConfigurationError:
            raise
        except Exception:
            raise PublicationPending('Deployment observation unavailable or unbound') from None

