#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

sudo cp "$SCRIPT_DIR/lorawan-backend.service" /etc/systemd/system/
sudo cp "$SCRIPT_DIR/lorawan-frontend.service" /etc/systemd/system/
sudo cp "$SCRIPT_DIR/lorawan-gateway.service" /etc/systemd/system/

sudo systemctl daemon-reload
sudo systemctl enable lorawan-backend.service
sudo systemctl enable lorawan-frontend.service
sudo systemctl enable lorawan-gateway.service

echo "Services installed and enabled."
echo "Start now with:"
echo "  sudo systemctl start lorawan-backend.service lorawan-frontend.service lorawan-gateway.service"
echo "Status check with:"
echo "  sudo systemctl status lorawan-backend.service lorawan-frontend.service lorawan-gateway.service"
