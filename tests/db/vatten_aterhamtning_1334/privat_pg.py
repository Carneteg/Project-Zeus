"""Verifiera den kastbara PG16-instansen innan en provklient får skriva."""

import os
from pathlib import Path
import subprocess


def private_psql(database="zeus_selftest_water1334"):
    host = Path(os.environ.get("PGHOST", ""))
    expected = Path(os.environ.get("ZEUS_1334_PGDATA", ""))
    if not host.is_absolute() or not expected.is_absolute():
        raise ValueError("Ange absoluta PGHOST (Unix-socket) och ZEUS_1334_PGDATA (privat datakatalog).")
    if "," in str(host):
        raise ValueError("PGHOST ska peka på en enda privat socketkatalog.")
    expected = expected.resolve(strict=True)
    # Samma parametrar gäller för kontrollen och för varje efterföljande psql-anrop.
    cmd = ["env", "-u", "PGHOSTADDR", "-u", "PGSERVICE", "-u", "PGSERVICEFILE", "-u", "PGOPTIONS",
           "psql", "-XAtqw", "-v", "ON_ERROR_STOP=1", "-h", str(host.resolve(strict=True)),
           "-p", os.environ.get("PGPORT", "5432"), "-U", os.environ.get("PGUSER", "postgres"),
           "-d", database]
    identity = subprocess.check_output(
        [*cmd, "-c", "select current_setting('data_directory'), current_setting('server_version_num'),"
                     " inet_server_addr() is null"], text=True,
    ).strip().split("|")
    if (len(identity) != 3 or not Path(identity[0]).is_absolute()
            or Path(identity[0]).resolve(strict=True) != expected
            or int(identity[1]) // 10000 != 16 or identity[2] != "t"):
        raise ValueError("Anslutningen gick inte till den angivna privata PG16-katalogen via Unix-socket.")
    return cmd


if __name__ == "__main__":
    private_psql(database="postgres")
