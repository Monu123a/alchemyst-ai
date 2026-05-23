#!/usr/bin/env bash
# deploy_engine.sh
# Deployment script for VM 1 (Central Engine / API Gateway)
# Run this on the Engine VM as root or via sudo.

set -euo pipefail

echo "=== [1/5] Updating system packages ==="
sudo apt-get update -y
sudo apt-get install -y curl git ufw

echo "=== [2/5] Installing the iii Engine binary ==="
# Download and execute the official installation script
curl -fsSL https://install.iii.dev/iii/main/install.sh | sh

# Ensure the binary is accessible system-wide
if [ -f "$HOME/.iii/bin/iii" ]; then
    sudo cp "$HOME/.iii/bin/iii" /usr/local/bin/iii
elif [ -f "/usr/local/bin/iii" ]; then
    echo "iii is already installed in /usr/local/bin/iii"
else
    # Fallback to check standard locations or copy from root if run under sudo
    sudo find / -name "iii" -type f -executable 2>/dev/null | grep -E "bin/iii" | head -n 1 | xargs -I {} sudo cp {} /usr/local/bin/iii || true
fi

# Set executable permission
sudo chmod +x /usr/local/bin/iii

# Verify installation
/usr/local/bin/iii -v || /usr/local/bin/iii --version

echo "=== [3/5] Setting up directories and configuration ==="
sudo mkdir -p /etc/iii
sudo mkdir -p /var/lib/iii/data
sudo mkdir -p /var/log/iii

# Copy engine configuration file
# (Assumes iii_engine_config.yaml is copied to /tmp/iii_engine_config.yaml by the deployment process)
if [ -f "/tmp/iii_engine_config.yaml" ]; then
    sudo cp /tmp/iii_engine_config.yaml /etc/iii/config.yaml
else
    echo "Error: /tmp/iii_engine_config.yaml not found! Please place the configuration there."
    exit 1
fi

sudo chown -R ubuntu:ubuntu /etc/iii /var/lib/iii /var/log/iii

echo "=== [4/5] Creating systemd service unit ==="
sudo tee /etc/systemd/system/iii-engine.service > /dev/null <<EOF
[Unit]
Description=iii Orchestration Engine
After=network.target

[Service]
Type=simple
User=ubuntu
WorkingDirectory=/var/lib/iii
ExecStart=/usr/local/bin/iii --config /etc/iii/config.yaml
Restart=always
RestartSec=5
LimitNOFILE=65536
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=multi-user.target
EOF

echo "=== [5/5] Launching the systemd service ==="
sudo systemctl daemon-reload
sudo systemctl enable iii-engine.service
sudo systemctl start iii-engine.service

echo "=== Central Engine status check ==="
sudo systemctl status iii-engine.service --no-pager

echo "=== Configuring Firewall Rules ==="
# Open ports 3111 (Public HTTP Trigger) and 49134 (WebSocket Worker Bridge)
sudo ufw allow 22/tcp
sudo ufw allow 3111/tcp
sudo ufw allow 49134/tcp
sudo ufw --force enable

echo "=== Deployment Completed Successfully! ==="
