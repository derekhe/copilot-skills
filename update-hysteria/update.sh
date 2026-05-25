#!/usr/bin/env bash
# Update Hysteria2 client (192.168.50.99) and remote servers to the latest version.
# Usage: bash update.sh [sudo_password]

set -euo pipefail

CLIENT="derekhe@192.168.50.99"
SUDO_PASS="${1:-}"

if [[ -z "$SUDO_PASS" ]]; then
  read -rsp "Enter sudo password for $CLIENT: " SUDO_PASS
  echo
fi

echo "=== Checking latest version ==="
LATEST=$(curl -fsSL https://api.github.com/repos/apernet/hysteria/releases/latest | grep tag_name | sed 's/.*"app\/\(.*\)".*/\1/')
echo "Latest: $LATEST"

echo ""
echo "=== Step 1: Update client (192.168.50.99) ==="
ssh "$CLIENT" "
  # Download install script via direct connection first
  curl -fsSL https://get.hy2.sh/ -o /tmp/hy2.sh

  # Run installer using local Hysteria HTTP proxy for fast GitHub download
  echo '$SUDO_PASS' | sudo -S bash -c '
    export http_proxy=http://127.0.0.1:4080
    export https_proxy=http://127.0.0.1:4080
    bash /tmp/hy2.sh
  '

  # Fix service file: installer changes ExecStart to \"server\" mode, but config.yaml is a client config
  if grep -q 'hysteria server --config' /etc/systemd/system/hysteria-server.service; then
    echo 'Fixing hysteria-server.service (server -> client mode)...'
    echo '$SUDO_PASS' | sudo -S sed -i 's|hysteria server --config|hysteria client --config|' /etc/systemd/system/hysteria-server.service
    echo '$SUDO_PASS' | sudo -S systemctl daemon-reload
    echo '$SUDO_PASS' | sudo -S systemctl restart hysteria-server.service
  fi
"

echo ""
echo "=== Step 2: Verify client services ==="
ssh "$CLIENT" "systemctl is-active hysteria-server.service hysteria-server2.service"

echo ""
echo "=== Step 3: Update proxy.april1985.com ==="
ssh "$CLIENT" "
  ssh -i ~/.ssh/id_rsa \
      -R 18080:127.0.0.1:4080 \
      root@proxy.april1985.com \
      'curl -fsSL https://get.hy2.sh/ -o /tmp/hy2.sh && \
       http_proxy=http://127.0.0.1:18080 https_proxy=http://127.0.0.1:18080 bash /tmp/hy2.sh'
"

echo ""
echo "=== Step 4: Update proxy6.april1985.com ==="
ssh "$CLIENT" "
  ssh -i ~/.ssh/id_rsa \
      -o StrictHostKeyChecking=no \
      -R 18080:127.0.0.1:5080 \
      root@proxy6.april1985.com \
      'curl -fsSL https://get.hy2.sh/ -o /tmp/hy2.sh && \
       http_proxy=http://127.0.0.1:18080 https_proxy=http://127.0.0.1:18080 bash /tmp/hy2.sh'
"

echo ""
echo "=== Final version check ==="
ssh "$CLIENT" "
  echo 'Client:'; hysteria version | grep Version
  echo 'proxy.april1985.com:'; ssh -i ~/.ssh/id_rsa root@proxy.april1985.com 'hysteria version | grep Version'
  echo 'proxy6.april1985.com:'; ssh -i ~/.ssh/id_rsa root@proxy6.april1985.com 'hysteria version | grep Version'
"

echo ""
echo "All nodes updated to $LATEST ✓"
