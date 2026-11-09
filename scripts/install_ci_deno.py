"""Install the pinned official Linux Deno binary without npm install scripts.

GitHub release downloads returned persistent HTTP 504. The official npm
distribution supplies the same Deno version; verify the entire archive before
extracting only its binary, and never execute package lifecycle scripts.
"""
import base64
import hashlib
import hmac
import io
import os
from pathlib import Path
import platform
import shutil
import subprocess
import tarfile
import urllib.request

VERSION = '2.5.6'
URL = 'https://registry.npmjs.org/@deno/linux-x64-glibc/-/linux-x64-glibc-2.5.6.tgz'
SHA512 = 'aYct9Vp1RgKR2yW9hyWGTIL0EN0MgqaBuD0fbnQHygd4ftSfd/aWcBB3+n7OTUX/YNWSxYkOMLV1N8RWUCj4jw=='
LIMIT = 128 * 1024 * 1024


def main():
    if platform.system() != 'Linux' or platform.machine() != 'x86_64':
        raise RuntimeError('Deno CI installation requires Linux x86_64')
    class NoRedirect(urllib.request.HTTPRedirectHandler):
        def redirect_request(self, *args, **kwargs):
            return None
    with urllib.request.build_opener(NoRedirect()).open(URL, timeout=60) as response:
        archive = response.read(LIMIT + 1)
    if len(archive) > LIMIT or not hmac.compare_digest(
            hashlib.sha512(archive).digest(), base64.b64decode(SHA512, validate=True)):
        raise RuntimeError('Official Deno archive checksum mismatch')
    target = Path(os.environ['RUNNER_TEMP']) / ('zeus-deno-' + VERSION)
    target.mkdir(mode=0o700, exist_ok=False)
    binary = target / 'deno'
    with tarfile.open(fileobj=io.BytesIO(archive), mode='r:gz') as package:
        member = package.getmember('package/deno')
        if not member.isfile() or not 0 < member.size <= LIMIT:
            raise RuntimeError('Unexpected official Deno package layout')
        with package.extractfile(member) as source, binary.open('xb') as output:
            shutil.copyfileobj(source, output)
    binary.chmod(0o700)
    version = subprocess.run([str(binary), '--version'], check=True, capture_output=True,
                             text=True, timeout=15).stdout
    if version.split()[:2] != ['deno', VERSION]:
        raise RuntimeError('Unexpected Deno version')
    with Path(os.environ['GITHUB_PATH']).open('a') as path_file:
        path_file.write(str(target) + '\n')
    print('Verified official npm archive SHA-512; ' + version.splitlines()[0])


if __name__ == '__main__':
    main()
