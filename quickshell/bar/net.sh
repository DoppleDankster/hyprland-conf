#!/usr/bin/env bash
# Prints one JSON line describing the primary network connection: the interface
# that carries the default route (ignores docker/bridge/vpn/k8s virtual interfaces).
#   {"type":"none"}                           when there is no default route
#   {"type":"ethernet"|"wifi", "iface", "ip", "gateway", "speed", "ssid", "signal", "rx", "tx"}
set -uo pipefail

route=$(ip -4 route show default 2>/dev/null | head -1)
[ -z "$route" ] && route=$(ip -6 route show default 2>/dev/null | head -1)

iface=$(awk '{for (i = 1; i < NF; i++) if ($i == "dev") { print $(i+1); exit }}' <<<"$route")
gateway=$(awk '{for (i = 1; i < NF; i++) if ($i == "via") { print $(i+1); exit }}' <<<"$route")

if [ -z "$iface" ] || [ ! -d "/sys/class/net/$iface" ]; then
    echo '{"type":"none"}'
    exit 0
fi

sys="/sys/class/net/$iface"
ip4=$(ip -4 -o addr show dev "$iface" 2>/dev/null | awk '{print $4; exit}')
rx=$(cat "$sys/statistics/rx_bytes")
tx=$(cat "$sys/statistics/tx_bytes")

type="ethernet"; ssid=""; signal=""; speed=""
if [ -d "$sys/wireless" ]; then
    type="wifi"
    # IN-USE is "*" for the connected access point; --rescan no avoids triggering a scan
    IFS=: read -r _ ssid signal < <(nmcli -t -f IN-USE,SSID,SIGNAL device wifi list ifname "$iface" --rescan no 2>/dev/null | grep '^\*')
else
    speed=$(cat "$sys/speed" 2>/dev/null) # Mbps, may be unavailable
fi

jq -nc \
    --arg type "$type" --arg iface "$iface" --arg ip "${ip4:-}" --arg gateway "${gateway:-}" \
    --arg speed "${speed:-}" --arg ssid "${ssid:-}" --arg signal "${signal:-}" \
    --argjson rx "$rx" --argjson tx "$tx" \
    '{type: $type, iface: $iface, ip: $ip, gateway: $gateway, speed: $speed,
      ssid: $ssid, signal: $signal, rx: $rx, tx: $tx}'
