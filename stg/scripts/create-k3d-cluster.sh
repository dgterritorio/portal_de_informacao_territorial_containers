#!/bin/bash

# PoInT Platform - Create k3d Cluster
# This script creates a k3d cluster optimized for PoInT deployment

set -e

CLUSTER_NAME="${1:-point}"
AGENTS="${2:-1}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
K3S_DIR="$(dirname "$SCRIPT_DIR")"

echo "========================================="
echo "PoInT Platform - k3d Cluster Creation"
echo "========================================="
echo ""
echo "Cluster name: $CLUSTER_NAME"
echo "Agent nodes: $AGENTS"
echo ""

# Check if k3d is installed
if ! command -v k3d &> /dev/null; then
    echo "Error: k3d is not installed"
    echo ""
    echo "Install k3d:"
    echo "  macOS:   brew install k3d"
    echo "  Linux:   curl -s https://raw.githubusercontent.com/k3d-io/k3d/main/install.sh | bash"
    echo "  Windows: choco install k3d"
    exit 1
fi

# Check if Docker is running
if ! docker ps &> /dev/null; then
    echo "Error: Docker is not running"
    echo "Please start Docker Desktop and try again"
    exit 1
fi

echo "✓ k3d is installed"
echo "✓ Docker is running"
echo ""

# Check if cluster already exists
if k3d cluster list | grep -q "^$CLUSTER_NAME"; then
    echo "Warning: Cluster '$CLUSTER_NAME' already exists"
    read -p "Do you want to delete and recreate it? (yes/no): " -r
    echo ""
    if [[ $REPLY =~ ^[Yy][Ee][Ss]$ ]]; then
        echo "Deleting existing cluster..."
        k3d cluster delete "$CLUSTER_NAME"
        echo ""
    else
        echo "Using existing cluster"
        kubectl config use-context "k3d-$CLUSTER_NAME"
        exit 0
    fi
fi

# Create storage directory
STORAGE_DIR="/tmp/k3d-$CLUSTER_NAME-storage"
mkdir -p "$STORAGE_DIR"
echo "Created storage directory: $STORAGE_DIR"
echo ""

# Create k3d cluster
echo "Creating k3d cluster..."
echo ""

k3d cluster create "$CLUSTER_NAME" \
  --port "80:30100@server:0" \
  --port "443:30443@server:0" \
  --port "30000:30000@server:0" \
  --port "30001:30001@server:0" \
  --port "30081:30081@server:0" \
  --port "30180:30180@server:0" \
  --port "30002:30002@server:0" \
  --port "30090:30090@server:0" \
  --port "30080:30080@server:0" \
  --agents "$AGENTS" \
  --volume "$STORAGE_DIR:/var/lib/rancher/k3s/storage@all"

echo "Copying traefik customization ingress/traefik-prepoint.yaml to /var/lib/rancher/k3s/server/manifests/"
echo ""
sudo cp $K3S_DIR/ingress/traefik-prepoint.yaml /var/lib/rancher/k3s/server/manifests/traefik-prepoint.yaml

echo ""
echo "========================================="
echo "Cluster Created Successfully!"
echo "========================================="
echo ""

# Verify cluster
echo "Verifying cluster..."
kubectl cluster-info
echo ""

echo "Nodes:"
kubectl get nodes
echo ""

echo "========================================="
echo "Cluster Information"
echo "========================================="
echo "Cluster name:    $CLUSTER_NAME"
echo "Context:         k3d-$CLUSTER_NAME"
echo "Nodes:           1 server + $AGENTS agents"
echo "Storage:         $STORAGE_DIR"
echo ""
echo "Port Mappings:"
echo "  30000 → Point Web"
echo "  30001 → Point Backoffice"
echo "  30081 → Point Integration Service"
echo "  30180 → Keycloak"
echo "  30002 → Grafana"
echo "  30090 → Prometheus"
echo ""
echo "========================================="
echo "Next Steps"
echo "========================================="
echo "1. Deploy PoInT platform:"
echo "   cd deploy/k3s"
echo "   ./scripts/deploy-all.sh"
echo ""
echo "2. Monitor deployment:"
echo "   kubectl get pods -n point -w"
echo ""
echo "3. Access services at:"
echo "   http://<domain> (Point Web)"
echo "   http://<domain>/backoffice (Point Backoffice)"
echo "   http://<domain>/api (API)"
echo "   http://<domain>/auth (Keycloak)"
echo "   http://<domain>/grafana (Grafana)"
echo ""
echo "To delete cluster:"
echo "   k3d cluster delete $CLUSTER_NAME"
echo ""

