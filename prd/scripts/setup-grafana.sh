#!/bin/bash
# =============================================================================
# Grafana Deployment Script
# =============================================================================
# This script deploys Grafana with automatic provisioning of datasources
# and dashboards to the Kubernetes cluster.
#
# Usage: Run from tst/scripts directory
#   cd tst/scripts
#   ./setup-grafana.sh
# =============================================================================

set -e

NAMESPACE="point"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GRAFANA_DIR="$SCRIPT_DIR/../monitoring/grafana"

echo "=========================================="
echo "Deploying Grafana with Provisioning"
echo "=========================================="
echo ""

# Check if we can find the Grafana directory
if [ ! -f "$GRAFANA_DIR/deployment.yaml" ]; then
    echo "Error: Cannot find Grafana deployment files at $GRAFANA_DIR"
    echo "Expected to run from: tst/scripts/"
    exit 1
fi

echo "Using Grafana directory: $GRAFANA_DIR"
echo ""

# Create namespace if it doesn't exist
echo "1. Ensuring namespace '$NAMESPACE' exists..."
kubectl create namespace $NAMESPACE --dry-run=client -o yaml | kubectl apply -f -
echo "   ✓ Namespace ready"
echo ""

# Apply ConfigMaps
echo "2. Applying provisioning ConfigMaps..."
kubectl apply -f $GRAFANA_DIR/configmap.yaml
echo "   ✓ Datasources and dashboard provider configured"
echo ""

echo "3. Applying dashboard ConfigMaps..."
kubectl apply -f $GRAFANA_DIR/dashboards-configmap.yaml
kubectl apply -f $GRAFANA_DIR/dashboard-logs-cm.yaml
echo "   ✓ Dashboards loaded (3 dashboards)"
echo ""

# Apply PVC
echo "4. Applying PersistentVolumeClaim..."
if [ -f "$GRAFANA_DIR/pvc.yaml" ]; then
    kubectl apply -f $GRAFANA_DIR/pvc.yaml
    echo "   ✓ PVC created/updated"
else
    echo "   ⚠ PVC file not found, skipping..."
fi
echo ""

# Apply Deployment
echo "5. Applying Grafana deployment..."
kubectl apply -f $GRAFANA_DIR/deployment.yaml
echo "   ✓ Deployment created/updated"
echo ""

# Apply Service
echo "6. Applying Grafana service..."
kubectl apply -f $GRAFANA_DIR/service.yaml
echo "   ✓ Service created/updated"
echo ""

# Wait for deployment to be ready
echo "7. Waiting for Grafana to be ready..."
kubectl rollout status deployment/grafana -n $NAMESPACE --timeout=120s
echo "   ✓ Grafana is ready"
echo ""

# Show status
echo "=========================================="
echo "Deployment Complete!"
echo "=========================================="
echo ""
echo "Grafana Status:"
kubectl get pods -n $NAMESPACE -l app=grafana
echo ""
echo "ConfigMaps:"
kubectl get configmaps -n $NAMESPACE | grep grafana
echo ""
echo "Access Grafana:"
echo "  - URL: https://pointdev.work/grafana"
echo "  - User: admin"
echo "  - Password: (from point-secrets)"
echo ""
echo "Provisioned Resources:"
echo "  - Datasources: Prometheus, Loki"
echo "  - Dashboards: Backoffice Overview, Logs Monitoring, Security Monitoring"
echo ""

