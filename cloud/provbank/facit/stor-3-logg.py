import re
from datetime import datetime, timezone

_RAD = re.compile(r"(\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2})Z (INFO|VARNING|FEL) ([^\s:]+): .*", re.S)


def sammanfatta(rader):
    antal = {"INFO": 0, "VARNING": 0, "FEL": 0}
    fel, tider, ogiltiga = set(), [], 0
    for rad in rader:
        m = _RAD.fullmatch(rad) if isinstance(rad, str) else None
        try:
            tid = datetime.strptime(m.group(1), "%Y-%m-%dT%H:%M:%S").replace(tzinfo=timezone.utc) if m else None
        except ValueError:
            tid = None
        if tid is None:
            ogiltiga += 1
            continue
        antal[m.group(2)] += 1
        if m.group(2) == "FEL":
            fel.add(m.group(3))
        tider.append(tid)
    tider.sort()
    tystnad = max((int((b - a).total_seconds()) for a, b in zip(tider, tider[1:])), default=0)
    return {"antal": antal, "kallor_med_fel": sorted(fel), "langsta_tystnad_s": tystnad, "ogiltiga": ogiltiga}
