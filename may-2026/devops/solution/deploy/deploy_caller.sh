#!/usr/bin/env bash
# deploy_caller.sh
# Deployment script for VM 2 (Caller Worker)
# Run this on the Caller Worker VM as: sudo ./deploy_caller.sh <engine_private_ip>

set -euo pipefail

if [ "$#" -ne 1 ]; then
    echo "Usage: $0 <engine_private_ip>"
    echo "Example: $0 10.0.1.10"
    exit 1
fi

ENGINE_IP=$1

echo "=== [1/5] Installing Node.js LTS (NodeSource) ==="
sudo apt-get update -y
sudo apt-get install -y curl git ca-certificates gnupg

# Add NodeSource GPG key and repository
sudo mkdir -p /etc/apt/keyrings
curl -fsSL https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key | sudo gpg --dearmor -o /etc/apt/keyrings/nodesource.gpg

# We install Node.js 20 LTS
echo "deb [signed-by=/etc/apt/keyrings/nodesource.gpg] https://deb.nodesource.com/node_20.x nodistro main" | sudo tee /etc/apt/sources.list.d/nodesource.list
sudo apt-get update -y
sudo apt-get install -y nodejs

# Verify versions
node -v
npm -v

echo "=== [2/5] Setting up directories and copying files ==="
sudo mkdir -p /var/lib/iii/caller-worker

# Assumes the caller-worker files are placed in /tmp/caller-worker by the deployment process
if [ -d "/tmp/caller-worker" ]; then
    sudo cp -r /tmp/caller-worker/* /var/lib/iii/caller-worker/
else
    echo "Error: /tmp/caller-worker directory not found! Please place the worker files there."
    exit 1
fi

echo "=== [3/5] Installing npm dependencies ==="
cd /var/lib/iii/caller-worker
sudo npm install

# Adjust ownership
sudo chown -R ubuntu:ubuntu /var/lib/iii/caller-worker

echo "=== [4/5] Creating systemd service unit ==="
sudo tee /etc/systemd/system/iii-caller.service > /dev/null <<EOF
[Unit]
Description=iii Caller Worker (TypeScript)
After=network.target

[Service]
Type=simple
User=ubuntu
WorkingDirectory=/var/lib/iii/caller-worker
Environment=III_URL=ws://${ENGINE_IP}:49134
Environment=NODE_ENV=production
ExecStart=/usr/bin/npm run dev
Restart=always
RestartSec=5
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=multi-user.target
EOF

echo "=== [5/5] Launching the systemd service ==="
sudo systemctl daemon-reload
sudo systemctl enable iii-caller.service
sudo systemctl start iii-caller.service

echo "=== Caller Worker status check ==="
sudo systemctl status iii-caller.service --no-pager

echo "=== Deployment Completed Successfully! ==="
