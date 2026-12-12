#!/usr/bin/env bash
# MediCore HMS — One-Line Zero-USB Linux Server Installer
# Usage:  curl -fsSL https://downloads.tensorline.in/install.sh | sudo bash
set -euo pipefail

MANIFEST_URL="${MEDICORE_MANIFEST_URL:-https://updates.tensorline.in/channels/stable.json}"
TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TMPDIR"' EXIT

echo "============================================================"
echo "  MediCore HMS — Zero-USB Linux Server Installer"
echo "============================================================"

if [ "$(id -u)" -ne 0 ]; then
  echo "[!] Please run with sudo:  curl -fsSL https://downloads.tensorline.in/install.sh | sudo bash"
  exit 1
fi

command -v curl >/dev/null 2>&1 || { echo "[!] curl is required."; exit 1; }
command -v sha256sum >/dev/null 2>&1 || { echo "[!] sha256sum is required."; exit 1; }

echo "Checking latest release manifest from $MANIFEST_URL ..."
curl -fsSL "$MANIFEST_URL" -o "$TMPDIR/stable.json"

parse_json() {
  if command -v python3 >/dev/null 2>&1; then
    python3 - "$TMPDIR/stable.json" "$1" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
k = sys.argv[2]
arts = d.get("artifacts", {})
if k == "version": print(d.get("version", ""))
elif k == "deb_url": print((arts.get("linux-deb") or {}).get("url", ""))
elif k == "deb_sha": print((arts.get("linux-deb") or {}).get("sha256", ""))
elif k == "bin_url": print((arts.get("linux-x64") or {}).get("url", ""))
elif k == "bin_sha": print((arts.get("linux-x64") or {}).get("sha256", ""))
PY
  elif command -v node >/dev/null 2>&1; then
    node -e "const d=require(process.argv[1]),a=d.artifacts||{};const m={version:d.version||'',deb_url:(a['linux-deb']||{}).url||'',deb_sha:(a['linux-deb']||{}).sha256||'',bin_url:(a['linux-x64']||{}).url||'',bin_sha:(a['linux-x64']||{}).sha256||''};console.log(m[process.argv[2]]||'');" "$TMPDIR/stable.json" "$1"
  else
    echo "[!] python3 or node is required to parse the release manifest." >&2
    exit 1
  fi
}

VER="$(parse_json version)"
DEB_URL="$(parse_json deb_url)"
DEB_SHA="$(parse_json deb_sha)"
BIN_URL="$(parse_json bin_url)"
BIN_SHA="$(parse_json bin_sha)"

echo "Latest MediCore version: v$VER"

if command -v dpkg >/dev/null 2>&1 && [ -n "$DEB_URL" ] && [ -n "$DEB_SHA" ]; then
  echo "Downloading Debian package..."
  curl -fSL "$DEB_URL" -o "$TMPDIR/medicore.deb"
  echo "$DEB_SHA  $TMPDIR/medicore.deb" | sha256sum -c -
  apt-get update -qq || true
  apt-get install -y "$TMPDIR/medicore.deb" || dpkg -i "$TMPDIR/medicore.deb"
elif [ -n "$BIN_URL" ] && [ -n "$BIN_SHA" ]; then
  echo "Downloading Linux server binary..."
  curl -fSL "$BIN_URL" -o "$TMPDIR/MediCore"
  echo "$BIN_SHA  $TMPDIR/MediCore" | sha256sum -c -
  mkdir -p /opt/medicore
  install -m 0755 "$TMPDIR/MediCore" /opt/medicore/MediCore
  cat >/etc/systemd/system/medicore.service <<'SVC'
[Unit]
Description=MediCore Hospital Management System
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
WorkingDirectory=/opt/medicore
ExecStart=/opt/medicore/MediCore
Restart=on-failure
RestartSec=3
Environment=HMS_OPEN=0

[Install]
WantedBy=multi-user.target
SVC
  systemctl daemon-reload
  systemctl enable --now medicore
else
  echo "[!] No compatible Linux package found in $MANIFEST_URL"
  exit 1
fi

LAN_IP="$(hostname -I 2>/dev/null | awk '{print $1}' || echo 'localhost')"
echo ""
echo "============================================================"
echo "  MediCore v$VER installed and running!"
echo "  Open on this PC:    http://localhost:8765"
echo "  Zero-USB Setup QR:  http://${LAN_IP}:8765/setup"
echo "============================================================"
