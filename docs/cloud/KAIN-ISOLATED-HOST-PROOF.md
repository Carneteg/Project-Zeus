# Kain — verkligt värdprov för isolerad launcher

Status: **körbar acceptanskontroll, inte aktivering**.

`cloud/kain/isolated_launcher_host_proof.py` är nästa grind för paket B. Den
kör ingen modell, läser inga credentials och anropar varken gateway, Supabase
eller internet. Den ska köras på Kain i samma systemd-skydd och delegerade
cgroup-v2-gräns som en framtida runner.

## Förutsättningar

- exakt granskad PR-head är utcheckad i en lokal, vanlig Git-klon;
- `/usr/bin/bwrap` finns och får skapa PID-, IPC-, UTS- och nätverksnamespace;
- Linux har `pidfd_open` och `pidfd_send_signal`;
- processen har en **snäv, dedikerad och skrivbar** delegerad cgroup-v2-katalog;
- provet körs som Kains tjänsteanvändare, inte med bredare rättigheter.

Använd inte `/sys/fs/cgroup` eller en hel user-slice som argument. Skapa eller
välj den underkatalog som systemd uttryckligen delegerat till Kain och kör:

```sh
cd /absolut/sokvag/till/Project-Zeus
python3 -m cloud.kain.isolated_launcher_host_proof \
  --source-repo "$PWD" \
  --base-commit "$(git rev-parse HEAD)" \
  --cgroup-root /sys/fs/cgroup/EXAKT-DELEGERAD-KAIN-KATALOG
```

Ett godkänt prov skriver exakt ett JSON-objekt med `"status":"passed"` och
hashar för bubblewrap, Python och provskriptet. Ett blockerat prov skriver
`"status":"blocked"`, ger exit 2 och får inte kringgås med en svagare
fallback.

## Vad som provas på riktigt

- modellen och verifieraren får separata nätverksnamespace utan externa
  interface;
- modellen ser inte Git-metadata och kan bara skriva den exakta allowlistfilen;
- en `setsid` + double-fork-process som ignorerar SIGTERM ligger kvar i samma
  riktiga cgroup och måste tömmas med TERM → KILL → wait;
- modellens hela processdomän är tom innan arbetsytan fryses;
- verifieraren kör separat, utan modellmiljö och mot read-only arbetsyta;
- timeout, outputtak och kvarlämnade cgroup-kataloger är terminala fel;
- kontrollkod och launcher måste byte-matcha samma bundna Git-commit som
  testas.

Ett grönt värdprov godkänner bara paket B:s runtimegräns. Det kopplar inte in
`host_runner.py`, `delivery_verifier.py`, `poller.py` eller replayledgern och
det ger inte tillstånd för modelltrafik, tjänstestart eller produktion.
