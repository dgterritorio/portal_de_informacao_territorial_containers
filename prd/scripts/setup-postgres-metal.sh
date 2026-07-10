#!/bin/bash

# =============================================================================
# Setup PostgreSQL 16 + pgvector on Metal (PRD Environment)
# =============================================================================
# This script installs PostgreSQL 16 with the pgvector extension on an Ubuntu VM,
# creates the required databases and users for the PoInT platform.
#
# PRD: PostgreSQL runs on metal (192.168.2.39) instead of in the k3s cluster.
#
# Usage:
#   sudo ./setup-postgres-metal.sh
#
# Databases created:
#   point       — Main application database (Flyway migrations)
#   keycloak    — Keycloak identity management

#   umami       — Umami analytics
#   siteindex   — Point Intelligence crawler/vector search (pgvector enabled)
#
# Users created:
#   postgres    — Superuser (already exists, password set)
#   indexer     — Used by point-intelligence for vector search
# =============================================================================

set -e

# Configuration
PG_VERSION="16"
POSTGRES_PASSWORD=""  # Set via environment variable or prompt
INDEXER_PASSWORD=""   # Set via environment variable or prompt

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

info()  { echo -e "${GREEN}[INFO]${NC}  $*"; }
warn()  { echo -e "${YELLOW}[WARN]${NC}  $*"; }
error() { echo -e "${RED}[ERROR]${NC} $*" >&2; exit 1; }

echo "=============================================="
echo "  PoInT PRD - PostgreSQL on Metal Setup"
echo "=============================================="
echo ""

# Must run as root
if [ "$(id -u)" -ne 0 ]; then
    error "This script must be run as root (sudo)."
fi

# Prompt for passwords if not set via environment
if [ -z "$POSTGRES_PASSWORD" ]; then
    read -sp "Enter postgres user password: " POSTGRES_PASSWORD
    echo ""
    if [ -z "$POSTGRES_PASSWORD" ]; then
        error "Postgres password cannot be empty."
    fi
fi

if [ -z "$INDEXER_PASSWORD" ]; then
    read -sp "Enter indexer user password: " INDEXER_PASSWORD
    echo ""
    if [ -z "$INDEXER_PASSWORD" ]; then
        error "Indexer password cannot be empty."
    fi
fi

# ─── Install PostgreSQL 16 ───────────────────────────────────────────────────

info "Installing PostgreSQL ${PG_VERSION}..."

# Add PostgreSQL official APT repository (modern keyring method — apt-key is deprecated)
apt-get update -qq
apt-get install -y -qq wget gnupg2 lsb-release

PG_KEYRING="/usr/share/keyrings/postgresql-archive-keyring.gpg"
wget --quiet -O - https://www.postgresql.org/media/keys/ACCC4CF8.asc | gpg --dearmor -o "$PG_KEYRING"
echo "deb [signed-by=${PG_KEYRING}] http://apt.postgresql.org/pub/repos/apt $(lsb_release -cs)-pgdg main" > /etc/apt/sources.list.d/pgdg.list

apt-get update -qq
apt-get install -y -qq postgresql-${PG_VERSION} postgresql-contrib-${PG_VERSION}

info "PostgreSQL ${PG_VERSION} installed."

# ─── Install pgvector Extension ──────────────────────────────────────────────

info "Installing pgvector extension..."

apt-get install -y -qq postgresql-${PG_VERSION}-pgvector || {
    warn "pgvector package not found in apt. Building from source..."
    apt-get install -y -qq build-essential git postgresql-server-dev-${PG_VERSION}
    cd /tmp
    rm -rf pgvector
    git clone --branch v0.7.4 https://github.com/pgvector/pgvector.git
    cd pgvector
    make
    make install
    cd /
    rm -rf /tmp/pgvector
    info "pgvector built and installed from source."
}

info "pgvector extension ready."

# ─── Configure PostgreSQL ────────────────────────────────────────────────────

info "Configuring PostgreSQL..."

PG_CONF="/etc/postgresql/${PG_VERSION}/main/postgresql.conf"
PG_HBA="/etc/postgresql/${PG_VERSION}/main/pg_hba.conf"

# Listen on all interfaces (k3s pods need to connect)
sed -i "s/^#listen_addresses = 'localhost'/listen_addresses = '*'/" "$PG_CONF"

# Allow connections from k3s pod network (typically 10.42.0.0/16 for k3s)
if ! grep -q "10\.42\.0\.0/16" "$PG_HBA"; then
    echo "# Allow connections from k3s pod network" >> "$PG_HBA"
    echo "host    all             all             10.42.0.0/16           md5" >> "$PG_HBA"
fi

# Allow connections from localhost
if ! grep -q "127\.0\.0\.1/32" "$PG_HBA"; then
    echo "host    all             all             127.0.0.1/32           md5" >> "$PG_HBA"
fi

# ─── Configure Firewall ──────────────────────────────────────────────────────

info "Configuring firewall for k3s pod access..."

if command -v ufw &>/dev/null && ufw status | grep -q "active"; then
    # Allow PostgreSQL connections from k3s pod network
    if ! ufw status | grep -q "10.42.0.0/16"; then
        ufw allow from 10.42.0.0/16 to any port 5432 proto tcp comment "k3s pods -> PostgreSQL"
        info "UFW rule added: allow 10.42.0.0/16 -> port 5432"
    else
        info "UFW rule already exists for k3s pod network."
    fi
else
    warn "UFW is not active. If you enable it later, run:"
    warn "  ufw allow from 10.42.0.0/16 to any port 5432 proto tcp comment 'k3s pods -> PostgreSQL'"
fi

# Restart PostgreSQL to apply changes
systemctl restart postgresql
systemctl enable postgresql

info "PostgreSQL configured and restarted."

# ─── Create Databases and Users ──────────────────────────────────────────────

info "Creating databases and users..."

sudo -u postgres psql -c "ALTER USER postgres WITH PASSWORD '${POSTGRES_PASSWORD}';"

# Create databases
for DB_NAME in point keycloak umami siteindex; do
    sudo -u postgres psql -c "CREATE DATABASE ${DB_NAME};" 2>/dev/null || warn "Database '${DB_NAME}' already exists — skipping."
    sudo -u postgres psql -c "GRANT ALL PRIVILEGES ON DATABASE ${DB_NAME} TO postgres;"
    info "Database '${DB_NAME}' ready."
done

# Create indexer user for point-intelligence
sudo -u postgres psql -c "CREATE USER indexer WITH PASSWORD '${INDEXER_PASSWORD}';" 2>/dev/null || warn "User 'indexer' already exists — skipping."
sudo -u postgres psql -c "GRANT ALL PRIVILEGES ON DATABASE siteindex TO indexer;"

# Enable pgvector extension on siteindex database
sudo -u postgres psql -d siteindex -c "CREATE EXTENSION IF NOT EXISTS vector;"
info "pgvector extension enabled on 'siteindex' database."

# ─── Verify Setup ────────────────────────────────────────────────────────────

info "Verifying PostgreSQL setup..."

echo ""
echo "Databases:"
sudo -u postgres psql -c "\l" | grep -E "point|keycloak|umami|siteindex"

echo ""
echo "Extensions on siteindex:"
sudo -u postgres psql -d siteindex -c "\dx" | grep vector || warn "pgvector extension not found on siteindex."

echo ""
echo "Connection test:"
if pg_isready -h 127.0.0.1 -p 5432; then
    info "PostgreSQL is accepting connections on 127.0.0.1:5432"
else
    warn "PostgreSQL is not accepting connections — check configuration."
fi

# ─── Verify Pod-to-Metal Connectivity ────────────────────────────────────────

info "Testing connectivity from k3s pod network..."

# Check if k3s is running and we can schedule a test pod
if command -v kubectl &>/dev/null && kubectl cluster-info &>/dev/null; then
    info "Running connectivity test from a k3s pod..."

    # Run a temporary pod that attempts to connect to PostgreSQL on the host IP
    KUBE_TEST=$(kubectl run pg-connectivity-test --image=postgres:16-alpine --restart=Never --rm -i --quiet -- \
        pg_isready -h 192.168.2.39 -p 5432 2>&1) || true

    if echo "$KUBE_TEST" | grep -q "accepting connections"; then
        info "✅ k3s pods CAN reach PostgreSQL at 192.168.2.39:5432"
    else
        warn "❌ k3s pods CANNOT reach PostgreSQL at 192.168.2.39:5432"
        warn "   This may be caused by:"
        warn "   1. Firewall blocking traffic from 10.42.0.0/16 to port 5432"
        warn "   2. PostgreSQL not listening on 192.168.2.39 (check listen_addresses)"
        warn "   3. pg_hba.conf not allowing connections from 10.42.0.0/16"
        warn ""
        warn "   Troubleshooting commands:"
        warn "     sudo ufw allow from 10.42.0.0/16 to any port 5432 proto tcp"
        warn "     sudo -u postgres psql -c \"SHOW listen_addresses;\""
        warn "     grep '10\.42\.0\.0/16' /etc/postgresql/${PG_VERSION}/main/pg_hba.conf"
    fi
else
    warn "kubectl not available or cluster not running — skipping pod connectivity test."
    warn "After deploying k3s, verify connectivity with:"
    warn "  kubectl run pg-test --image=postgres:16-alpine --rm -i -- pg_isready -h 192.168.2.39 -p 5432"
fi

# ─── Summary ─────────────────────────────────────────────────────────────────

echo ""
echo "=============================================="
echo "  PostgreSQL on Metal Setup Complete!"
echo "=============================================="
echo ""
echo "  Host:             192.168.2.39"
echo "  Port:             5432"
echo "  Databases:        point, keycloak, umami, siteindex"
echo "  pgvector:         enabled on siteindex"
echo ""
echo "  JDBC URLs for k8s deployments:"
echo "    Main DB:        jdbc:postgresql://192.168.2.39:5432/point"
echo "    Keycloak:       jdbc:postgresql://192.168.2.39:5432/keycloak"
echo "    Umami:          jdbc:postgresql://192.168.2.39:5432/umami"
echo "    Site Index:     jdbc:postgresql://192.168.2.39:5432/siteindex"
echo ""
echo "  Next steps:"
echo "    1. Update secrets.yaml with the postgres and indexer passwords"
echo "    2. Run ./scripts/add-ssl-certs.sh to create the TLS secret"
echo "    3. Run ./scripts/create-ghcr-secret.sh to create the GHCR secret"
echo "    4. Run ./scripts/deploy-all.sh to deploy all services"
echo ""