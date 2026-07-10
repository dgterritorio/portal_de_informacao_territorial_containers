#!/bin/bash

# =============================================================================
# Setup k3s on Metal (PRD Environment)
# =============================================================================
# This script installs k3s on an Ubuntu VM with the correct configuration
# for the PoInT PRD environment.
#
# Key configuration:
#   - --write-kubeconfig-mode 644  (non-root kubectl access)
#   - --tls-san 192.168.2.39       (VM IP in API server cert SANs)
#   - Traefik enabled (default)     (ingress controller for ports 80/443)
#
# Usage:
#   sudo ./setup-k3s.sh
#
# After installation, verify with:
#   kubectl get nodes
#   kubectl get pods -A
# =============================================================================

set -e

# Constants
PRD_VM_IP="192.168.2.39"
KUBECONFIG_PATH="/etc/rancher/k3s/k3s.yaml"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

info()  { echo -e "${GREEN}[INFO]${NC}  $*"; }
warn()  { echo -e "${YELLOW}[WARN]${NC}  $*"; }
error() { echo -e "${RED}[ERROR]${NC} $*" >&2; exit 1; }

echo "=============================================="
echo "  PoInT PRD - k3s Setup"
echo "=============================================="
echo ""

# Must run as root
if [ "$(id -u)" -ne 0 ]; then
    error "This script must be run as root (sudo)."
fi

# ---------------------------------------------------------------------------
# 1. Check prerequisites
# ---------------------------------------------------------------------------
info "Checking prerequisites..."

# Verify this is Linux (k3s does not run on macOS)
if [ "$(uname -s)" != "Linux" ]; then
    error "k3s only runs on Linux. For macOS, use k3d instead."
fi

# Check if k3s is already installed
if command -v k3s &>/dev/null; then
    K3S_VERSION=$(k3s --version 2>/dev/null | head -1 || echo "unknown")
    warn "k3s is already installed: ${K3S_VERSION}"
    warn "To reinstall, run /usr/local/bin/k3s-uninstall.sh first."
    echo ""
    read -rp "Do you want to reconfigure the existing installation? (y/N): " RECONFIGURE
    if [ "${RECONFIGURE,,}" != "y" ]; then
        info "Skipping k3s installation. Verifying configuration..."
        # Just fix kubeconfig permissions and exit
        chmod 644 /etc/rancher/k3s/k3s.yaml 2>/dev/null || true
        info "Kubeconfig permissions set to 644."
        info "Done. Run 'kubectl get nodes' to verify."
        exit 0
    fi
    info "Uninstalling existing k3s..."
    /usr/local/bin/k3s-uninstall.sh 2>/dev/null || true
    # Remove stale kubeconfig that references old CA certificates
    if [ -f "${HOME}/.kube/config" ]; then
        info "Removing stale ~/.kube/config (references old CA certs)..."
        rm -f "${HOME}/.kube/config"
    fi
    sleep 5
fi

# ---------------------------------------------------------------------------
# 2. Install kubectl (if not present)
# ---------------------------------------------------------------------------
if ! command -v kubectl &>/dev/null; then
    info "Installing kubectl..."
    KUBECTL_VERSION=$(curl -L -s https://dl.k8s.io/release/stable.txt)
    curl -LO "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/amd64/kubectl"
    install -o root -g root -m 0755 kubectl /usr/local/bin/kubectl
    rm -f kubectl
    info "kubectl ${KUBECTL_VERSION} installed."
else
    info "kubectl already installed: $(kubectl version --client --short 2>/dev/null || kubectl version --client 2>/dev/null | head -1)"
fi

# ---------------------------------------------------------------------------
# 3. Install k3s
# ---------------------------------------------------------------------------
info "Installing k3s with --write-kubeconfig-mode 644 --tls-san ${PRD_VM_IP}..."

# Traefik is enabled (k3s default) — it listens on host ports 80/443 and routes
# traffic to the Nginx service via the Kubernetes Ingress resource.
# We add tls-san for the VM IP so the API server cert includes it (needed for remote kubectl)
curl -sfL https://get.k3s.io | sh -s - \
    --write-kubeconfig-mode 644 \
    --tls-san "${PRD_VM_IP}"

info "k3s installation complete."

# ---------------------------------------------------------------------------
# 3b. Apply Traefik custom configuration
# ---------------------------------------------------------------------------
info "Applying Traefik HelmChartConfig (insecureSkipVerify, externalTrafficPolicy, forwardedHeaders)..."
TRAEFIK_CONFIG="${SCRIPT_DIR}/../ingress/traefik-prepoint.yaml"
if [ -f "${TRAEFIK_CONFIG}" ]; then
    cp "${TRAEFIK_CONFIG}" /var/lib/rancher/k3s/server/manifests/traefik-prepoint.yaml
    info "traefik-prepoint.yaml installed to k3s manifests. Traefik will restart with new settings."
else
    warn "traefik-prepoint.yaml not found at ${TRAEFIK_CONFIG} — Traefik will use defaults."
    warn "Copy ingress/traefik-prepoint.yaml to /var/lib/rancher/k3s/server/manifests/ manually."
fi

# ---------------------------------------------------------------------------
# 3c. Configure firewall for Traefik ingress (ports 80/443)
# ---------------------------------------------------------------------------
info "Configuring UFW firewall for Traefik ingress controller..."

if command -v ufw &>/dev/null; then
    ufw allow 80/tcp
    ufw allow 443/tcp
    info "UFW rules added: 80/tcp (HTTP) and 443/tcp (HTTPS) for Traefik."
else
    warn "ufw not found. Manually ensure ports 80/tcp and 443/tcp are open for Traefik."
fi

# ---------------------------------------------------------------------------
# 4. Configure KUBECONFIG environment variable
# ---------------------------------------------------------------------------
info "Setting KUBECONFIG environment variable..."

# Add KUBECONFIG to ~/.bashrc for the calling user (even though script runs as root,
# we determine the SUDO_USER to configure their profile)
TARGET_USER="${SUDO_USER:-$(whoami)}"
TARGET_HOME=$(eval echo "~${TARGET_USER}")

if ! grep -q "KUBECONFIG=" "${TARGET_HOME}/.bashrc" 2>/dev/null; then
    echo "" >> "${TARGET_HOME}/.bashrc"
    echo "# k3s kubeconfig" >> "${TARGET_HOME}/.bashrc"
    echo "export KUBECONFIG=${KUBECONFIG_PATH}" >> "${TARGET_HOME}/.bashrc"
    info "Added KUBECONFIG to ${TARGET_HOME}/.bashrc"
else
    info "KUBECONFIG already set in ${TARGET_HOME}/.bashrc"
fi

# Also remove stale ~/.kube/config if it exists (it may reference old CA certs)
if [ -f "${TARGET_HOME}/.kube/config" ]; then
    info "Removing stale ${TARGET_HOME}/.kube/config..."
    rm -f "${TARGET_HOME}/.kube/config"
fi

# ---------------------------------------------------------------------------
# 5. Wait for k3s to be ready
# ---------------------------------------------------------------------------
info "Waiting for k3s node to be ready..."
export KUBECONFIG="${KUBECONFIG_PATH}"

MAX_WAIT=120
ELAPSED=0
until kubectl get nodes | grep -q " Ready"; do
    if [ "${ELAPSED}" -ge "${MAX_WAIT}" ]; then
        error "k3s node did not become ready within ${MAX_WAIT}s. Check: journalctl -u k3s"
    fi
    sleep 5
    ELAPSED=$((ELAPSED + 5))
    info "Waiting... (${ELAPSED}s/${MAX_WAIT}s)"
done

info "k3s node is ready!"

# ---------------------------------------------------------------------------
# 6. Verify installation
# ---------------------------------------------------------------------------
echo ""
info "=== k3s Installation Summary ==="
info "k3s version:    $(k3s --version | head -1)"
info "Kubeconfig:     ${KUBECONFIG_PATH} (mode 644)"
info "TLS SANs:       ${PRD_VM_IP} (API server accessible via this IP)"
info "kubectl access: $(kubectl get nodes -o wide 2>/dev/null || echo 'FAILED')"

echo ""
info "Next steps:"
info "  1. Run:  source ~/.bashrc   (to load KUBECONFIG env var)"
info "  2. Run:  ./scripts/setup-postgres-metal.sh"
info "  3. Run:  ./scripts/add-ssl-certs.sh"
info "  4. Run:  ./scripts/create-ghcr-secret.sh"
info "  5. Run:  ./scripts/deploy-all.sh"
echo ""
info "Done!"
