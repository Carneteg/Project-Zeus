#!/bin/sh
# Installerar Kains uppdragspoller som systemd user-tjänst.
#
# Token ska ALDRIG läggas i repot. EnvironmentFile skapas här utanför
# repot med chmod 600, och du fyller i värdena för hand (eller via din
# hemlighets-hanterare). Inget driftsätts mot Project Zeus utan ägarens
# explicita godkännande.
#
# Användning: sh cloud/kain/install.sh
set -eu

REPO=$(cd "$(dirname "$0")/../.." && pwd)
CONF_DIR="$HOME/.config/kain"
ENV_FIL="$CONF_DIR/kain.env"
SPOOL_DIR="$HOME/.local/state/kain/spool"
SYSTEMD_DIR="$HOME/.config/systemd/user"

mkdir -p "$CONF_DIR" "$SPOOL_DIR" "$SYSTEMD_DIR"
chmod 700 "$CONF_DIR" "$SPOOL_DIR"

if [ ! -f "$ENV_FIL" ]; then
    cat > "$ENV_FIL" <<'EOF'
# Kains gateway-uppkoppling. chmod 600, aldrig i repot.
# Hämta värdena från ägaren; token börjar på zkain_ och är 70 tecken.
KAIN_GATEWAY_URL=
KAIN_BEARER_TOKEN=
# Kommaseparerade uuid:n — måste matcha tokenens allowlist i zeus.
KAIN_WORKSPACES=
# Agentprofiler denna instans får exekvera.
KAIN_AGENT_PROFILES=
# Fast kommandoprefix för agentkörningen; envelopen skickas som sista argv.
KAIN_RUNNER=
EOF
    chmod 600 "$ENV_FIL"
    echo "skapade $ENV_FIL — fyll i värdena för hand (chmod 600)"
else
    chmod 600 "$ENV_FIL"
    echo "$ENV_FIL finns redan; rör den inte"
fi

sed "s|__REPO__|$REPO|g" "$REPO/cloud/kain/kain-poller.service" > "$SYSTEMD_DIR/kain-poller.service"

systemctl --user daemon-reload
systemctl --user enable --now kain-poller.service 2>/dev/null || {
    echo "Tjänsten är aktiverad men startade inte (saknad konfiguration?)"
    echo "Starta manuellt efter att $ENV_FIL fyllts i:"
    echo "  systemctl --user start kain-poller"
    exit 0
}
echo "kain-poller körs. Log: journalctl --user -u kain-poller -f"
