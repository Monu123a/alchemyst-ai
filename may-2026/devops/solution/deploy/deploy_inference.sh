#!/usr/bin/env bash
# deploy_inference.sh
# Deployment script for VM 3 (Inference Worker)
# Run this on the Inference Worker VM as: sudo ./deploy_inference.sh <engine_private_ip>

set -euo pipefail

if [ "$#" -ne 1 ]; then
    echo "Usage: $0 <engine_private_ip>"
    echo "Example: $0 10.0.1.10"
    exit 1
fi

ENGINE_IP=$1

echo "=== [1/6] Allocating and Enabling SWAP Memory (4GB) ==="
# Prevents PyTorch/accelerate installation memory starvation on micro/small instances
if [ ! -f "/swapfile" ]; then
    sudo fallocate -l 4G /swapfile
    sudo chmod 600 /swapfile
    sudo mkswap /swapfile
    sudo swapon /swapfile
    echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
    echo "Swap allocated successfully!"
else
    echo "Swap file already exists."
fi

echo "=== [2/6] Installing Python and virtualenv ==="
sudo apt-get update -y
sudo apt-get install -y python3 python3-pip python3-venv git

echo "=== [3/6] Setting up directories and copying files ==="
sudo mkdir -p /var/lib/iii/inference-worker

# Assumes the inference-worker files are placed in /tmp/inference-worker by the deployment process
if [ -d "/tmp/inference-worker" ]; then
    sudo cp -r /tmp/inference-worker/* /var/lib/iii/inference-worker/
else
    echo "Error: /tmp/inference-worker directory not found! Please place the worker files there."
    exit 1
fi

# Set initial ownership
sudo chown -R ubuntu:ubuntu /var/lib/iii/inference-worker

echo "=== [4/6] Creating Python virtualenv and installing dependencies ==="
sudo -u ubuntu -i bash -c "
    cd /var/lib/iii/inference-worker
    python3 -m venv venv
    source venv/bin/activate
    pip install --upgrade pip
    pip install --no-cache-dir -r requirements.txt
"

echo "=== [5/6] Pre-downloading Hugging Face Model Cache ==="
# Pre-downloads the model weights (Gemma-3-270m GGUF) as the ubuntu user
# This prevents timeouts when launching the systemd service for the first time
sudo -u ubuntu -i bash -c "
    cd /var/lib/iii/inference-worker
    source venv/bin/activate
    python3 -c \"
from transformers import AutoTokenizer, AutoModelForCausalLM
print('Downloading Gemma-3-270m tokenizer...')
AutoTokenizer.from_pretrained('ggml-org/gemma-3-270m-GGUF', gguf_file='gemma-3-270m-Q8_0.gguf')
print('Downloading Gemma-3-270m Q8 weights (approx 270MB)...')
AutoModelForCausalLM.from_pretrained('ggml-org/gemma-3-270m-GGUF', gguf_file='gemma-3-270m-Q8_0.gguf')
print('Model pre-download complete!')
\"
"

echo "=== [6/6] Creating systemd service unit ==="
sudo tee /etc/systemd/system/iii-inference.service > /dev/null <<EOF
[Unit]
Description=iii Inference Worker (Python Gemma-3)
After=network.target

[Service]
Type=simple
User=ubuntu
WorkingDirectory=/var/lib/iii/inference-worker
Environment=III_URL=ws://${ENGINE_IP}:49134
ExecStart=/var/lib/iii/inference-worker/venv/bin/python3 inference_worker.py
Restart=always
RestartSec=5
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=multi-user.target
EOF

echo "=== Launching the systemd service ==="
sudo systemctl daemon-reload
sudo systemctl enable iii-inference.service
sudo systemctl start iii-inference.service

echo "=== Inference Worker status check ==="
sudo systemctl status iii-inference.service --no-pager

echo "=== Deployment Completed Successfully! ==="
