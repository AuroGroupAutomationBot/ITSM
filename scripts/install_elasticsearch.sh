#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────
# install_elasticsearch.sh — Elasticsearch Server Bootstrap
# Run on: zammad-es-01 (GCE e2-standard-2)
# This script is used as a GCE metadata_startup_script
# ─────────────────────────────────────────────────────────────
set -euo pipefail

LOG_FILE="/var/log/elasticsearch-install.log"
exec > >(tee -a "$LOG_FILE") 2>&1

ES_VERSION="8.14.0"

echo "=== Elasticsearch Bootstrap — $(date -u) ==="

# ── 1. System Updates ────────────────────────────────────────
echo "[1/6] Updating system packages..."
apt-get update -qq
apt-get upgrade -y -qq

# ── 2. Install Java (required for ES) ───────────────────────
echo "[2/6] Installing Java..."
apt-get install -y -qq openjdk-17-jdk-headless

# ── 3. Install Elasticsearch ────────────────────────────────
echo "[3/6] Installing Elasticsearch ${ES_VERSION}..."
if ! dpkg -l | grep -q elasticsearch; then
    wget -q "https://artifacts.elastic.co/downloads/elasticsearch/elasticsearch-${ES_VERSION}-amd64.deb"
    dpkg -i "elasticsearch-${ES_VERSION}-amd64.deb"
    rm -f "elasticsearch-${ES_VERSION}-amd64.deb"
    echo "Elasticsearch ${ES_VERSION} installed"
else
    echo "Elasticsearch already installed"
fi

# ── 4. Configure Elasticsearch for Zammad ────────────────────
echo "[4/6] Configuring Elasticsearch for Zammad..."
cat > /etc/elasticsearch/elasticsearch.yml <<EOF
# ── Zammad-optimized Elasticsearch Configuration ──
cluster.name: zammad
node.name: zammad-es-01

# Listen on all interfaces (private VPC only, firewalled)
network.host: 0.0.0.0
http.port: 9200

# Single-node discovery
discovery.type: single-node

# Disable X-Pack security (internal-only, VPC protected)
xpack.security.enabled: false
xpack.security.enrollment.enabled: false

# Zammad-specific settings
http.max_content_length: 400mb
indices.query.bool.max_clause_count: 2000

# Memory settings
bootstrap.memory_lock: true

# Data and log paths
path.data: /var/lib/elasticsearch
path.logs: /var/log/elasticsearch
EOF

# ── 5. Install Zammad attachment plugin ──────────────────────
echo "[5/6] Installing ingest-attachment plugin..."
if ! /usr/share/elasticsearch/bin/elasticsearch-plugin list | grep -q ingest-attachment; then
    /usr/share/elasticsearch/bin/elasticsearch-plugin install -b ingest-attachment
    echo "ingest-attachment plugin installed"
else
    echo "ingest-attachment plugin already installed"
fi

# ── 6. Configure JVM Heap (50% of RAM, max 4 GB) ────────────
echo "[6/6] Configuring JVM heap..."
TOTAL_MEM_KB=$(grep MemTotal /proc/meminfo | awk '{print $2}')
HEAP_MB=$((TOTAL_MEM_KB / 1024 / 2))
# Cap at 4 GB for ES
if [ "$HEAP_MB" -gt 4096 ]; then
    HEAP_MB=4096
fi

cat > /etc/elasticsearch/jvm.options.d/heap.options <<EOF
-Xms${HEAP_MB}m
-Xmx${HEAP_MB}m
EOF

# Set memory lock limit
mkdir -p /etc/systemd/system/elasticsearch.service.d
cat > /etc/systemd/system/elasticsearch.service.d/override.conf <<EOF
[Service]
LimitMEMLOCK=infinity
EOF

# ── Start Elasticsearch ──────────────────────────────────────
systemctl daemon-reload
systemctl enable elasticsearch
systemctl start elasticsearch

# Wait for ES to start
echo "Waiting for Elasticsearch to start..."
for i in $(seq 1 30); do
    if curl -s http://localhost:9200 > /dev/null 2>&1; then
        echo "Elasticsearch is up!"
        curl -s http://localhost:9200
        break
    fi
    echo "  Attempt $i/30 — waiting..."
    sleep 5
done

# ── Install Cloud Ops Agent ──────────────────────────────────
echo "Installing Cloud Ops Agent..."
if ! systemctl is-active --quiet google-cloud-ops-agent; then
    curl -sSO https://dl.google.com/cloudagents/add-google-cloud-ops-agent-repo.sh
    bash add-google-cloud-ops-agent-repo.sh --also-install
    rm -f add-google-cloud-ops-agent-repo.sh
fi

echo "=== Elasticsearch bootstrap finished at $(date -u) ==="
