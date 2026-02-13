#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────
# install_zammad.sh — Zammad Application Server Bootstrap
# Run on: zammad-app-01 (GCE e2-standard-4)
# This script is used as a GCE metadata_startup_script
# ─────────────────────────────────────────────────────────────
set -euo pipefail

LOG_FILE="/var/log/zammad-install.log"
exec > >(tee -a "$LOG_FILE") 2>&1

echo "=== Zammad App Server Bootstrap — $(date -u) ==="

# ── 1. System Updates ────────────────────────────────────────
echo "[1/6] Updating system packages..."
apt-get update -qq
apt-get upgrade -y -qq

# ── 2. Install Docker ────────────────────────────────────────
echo "[2/6] Installing Docker..."
if ! command -v docker &> /dev/null; then
    curl -fsSL https://get.docker.com | sh
    systemctl enable docker
    systemctl start docker
    echo "Docker installed: $(docker --version)"
else
    echo "Docker already installed: $(docker --version)"
fi

# ── 3. Install Docker Compose ────────────────────────────────
echo "[3/6] Installing Docker Compose..."
if ! command -v docker-compose &> /dev/null; then
    COMPOSE_VERSION=$(curl -s https://api.github.com/repos/docker/compose/releases/latest | grep -oP '"tag_name": "\K[^"]+')
    curl -L "https://github.com/docker/compose/releases/download/${COMPOSE_VERSION}/docker-compose-$(uname -s)-$(uname -m)" \
        -o /usr/local/bin/docker-compose
    chmod +x /usr/local/bin/docker-compose
    echo "Docker Compose installed: $(docker-compose --version)"
else
    echo "Docker Compose already installed: $(docker-compose --version)"
fi

# ── 4. Install Google Cloud Ops Agent (Monitoring) ──────────
echo "[4/6] Installing Cloud Ops Agent..."
if ! systemctl is-active --quiet google-cloud-ops-agent; then
    curl -sSO https://dl.google.com/cloudagents/add-google-cloud-ops-agent-repo.sh
    bash add-google-cloud-ops-agent-repo.sh --also-install
    rm -f add-google-cloud-ops-agent-repo.sh
    echo "Cloud Ops Agent installed"
else
    echo "Cloud Ops Agent already running"
fi

# ── 5. Create Zammad directory structure ─────────────────────
echo "[5/6] Creating directory structure..."
ZAMMAD_DIR="/opt/zammad-docker"
mkdir -p "$ZAMMAD_DIR"/{zammad-config,docker}

# ── 6. Placeholder for Docker Compose setup ──────────────────
echo "[6/6] Bootstrap complete."
echo ""
echo "═══════════════════════════════════════════════════════"
echo "  NEXT STEPS (manual):"
echo "  1. Copy docker-compose.yml to $ZAMMAD_DIR/docker/"
echo "  2. Copy .env file with real IPs to $ZAMMAD_DIR/docker/"
echo "  3. Copy nginx.conf to $ZAMMAD_DIR/docker/"
echo "  4. Copy zammad-config/ to $ZAMMAD_DIR/"
echo "  5. cd $ZAMMAD_DIR/docker && docker-compose up -d"
echo "═══════════════════════════════════════════════════════"

echo "=== Bootstrap finished at $(date -u) ==="
