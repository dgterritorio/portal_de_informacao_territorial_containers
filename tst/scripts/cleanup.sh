#!/bin/bash

# PoInT Platform - Cleanup k3s Deployment
# This script removes all PoInT resources from the k3s cluster

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
K3S_DIR="$(dirname "$SCRIPT_DIR")"

echo "========================================="
echo "PoInT Platform - Cleanup"
echo "========================================="
echo ""
echo "WARNING: This will delete all PoInT resources from the k3s cluster!"
echo "This includes all data in persistent volumes."
echo ""
read -p "Are you sure you want to continue? (yes/no): " -r
echo ""

if [[ ! $REPLY =~ ^[Yy][Ee][Ss]$ ]]; then
    echo "Cleanup cancelled."
    exit 0
fi

# Check if kubectl is available
if ! command -v kubectl &> /dev/null; then
    echo "Error: kubectl is not installed or not in PATH"
    exit 1
fi

echo "Deleting all resources in the 'point' namespace..."
echo ""

# Delete applications
echo "Deleting applications..."
kubectl delete -f "$K3S_DIR/apps/point-integration-service/" --ignore-not-found=true
kubectl delete -f "$K3S_DIR/apps/point-web/" --ignore-not-found=true
kubectl delete -f "$K3S_DIR/apps/point-backoffice/" --ignore-not-found=true
kubectl delete -f "$K3S_DIR/apps/drupal/" --ignore-not-found=true
echo ""

# Delete ingress
echo "Deleting ingress..."
kubectl delete -f "$K3S_DIR/ingress/ingress.yaml" --ignore-not-found=true
echo ""

# Delete monitoring
echo "Deleting monitoring stack..."
kubectl delete -f "$K3S_DIR/monitoring/prometheus/" --ignore-not-found=true
kubectl delete -f "$K3S_DIR/monitoring/loki/" --ignore-not-found=true
kubectl delete -f "$K3S_DIR/monitoring/promtail/" --ignore-not-found=true
kubectl delete -f "$K3S_DIR/monitoring/grafana/" --ignore-not-found=true
echo ""

# Delete Keycloak
echo "Deleting Keycloak..."
kubectl delete -f "$K3S_DIR/auth/keycloak/" --ignore-not-found=true
echo ""

# Delete databases
echo "Deleting databases..."
kubectl delete -f "$K3S_DIR/database/postgres/" --ignore-not-found=true
kubectl delete -f "$K3S_DIR/database/redis/" --ignore-not-found=true
echo ""

# Delete base resources
echo "Deleting base resources..."
kubectl delete -f "$K3S_DIR/base/storage/persistent-volumes.yaml" --ignore-not-found=true
kubectl delete -f "$K3S_DIR/base/configmaps/postgres-init.yaml" --ignore-not-found=true
kubectl delete -f "$K3S_DIR/base/secrets/secrets.yaml" --ignore-not-found=true
echo ""

# Delete namespace
echo "Deleting namespace..."
kubectl delete -f "$K3S_DIR/namespace.yaml" --ignore-not-found=true
echo ""

echo "========================================="
echo "Cleanup Complete!"
echo "========================================="
echo ""
echo "All PoInT resources have been removed from the k3s cluster."
echo ""

