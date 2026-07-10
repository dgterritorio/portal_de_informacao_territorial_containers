#!/bin/bash

# PoInT Platform - Deploy All Services to k3s
# This script deploys all PoInT services to a k3s cluster

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
K3S_DIR="$(dirname "$SCRIPT_DIR")"

echo "========================================="
echo "PoInT Platform - k3s Deployment"
echo "========================================="
echo ""

# Check if kubectl is available
if ! command -v kubectl &> /dev/null; then
    echo "Error: kubectl is not installed or not in PATH"
    exit 1
fi

# Check if k3s is running
if ! kubectl cluster-info &> /dev/null; then
    echo "Error: Cannot connect to k3s cluster. Is k3s running?"
    exit 1
fi

echo "✓ kubectl is available"
echo "✓ k3s cluster is accessible"
echo ""

# Create namespace
echo "Creating namespace..."
kubectl apply -f "$K3S_DIR/namespace.yaml"
echo ""

# Deploy base resources (secrets, configmaps, storage)
echo "Deploying base resources..."
kubectl apply -f "$K3S_DIR/base/secrets/secrets.yaml"
kubectl apply -f "$K3S_DIR/base/configmaps/env-config.yaml"
kubectl apply -f "$K3S_DIR/base/configmaps/app-configs.yaml"
kubectl apply -f "$K3S_DIR/base/configmaps/postgres-init.yaml"
kubectl apply -f "$K3S_DIR/base/storage/persistent-volumes.yaml"
echo ""

# Deploy databases
echo "Deploying databases..."
kubectl apply -f "$K3S_DIR/database/postgres/"
kubectl apply -f "$K3S_DIR/database/redis/"
echo ""

# Wait for databases to be ready
echo "Waiting for databases to be ready..."
kubectl wait --for=condition=ready pod -l app=postgres -n point --timeout=300s
kubectl wait --for=condition=ready pod -l app=redis -n point --timeout=300s
echo "✓ Databases are ready"
echo ""

# Deploy Keycloak
echo "Deploying Keycloak..."
kubectl apply -f "$K3S_DIR/auth/keycloak/"
echo ""

# Wait for Keycloak to be ready
echo "Waiting for Keycloak to be ready..."
kubectl wait --for=condition=ready pod -l app=keycloak -n point --timeout=300s
echo "✓ Keycloak is ready"
echo ""

# Deploy monitoring stack
echo "Deploying monitoring stack..."
echo "  - Applying Prometheus RBAC..."
kubectl apply -f "$K3S_DIR/monitoring/prometheus/rbac.yaml"
echo "  - Deploying Prometheus..."
kubectl apply -f "$K3S_DIR/monitoring/prometheus/"
echo "  - Deploying Loki..."
kubectl apply -f "$K3S_DIR/monitoring/loki/"
echo "  - Applying Alloy RBAC..."
kubectl apply -f "$K3S_DIR/monitoring/alloy/rbac.yaml"
echo "  - Deploying Alloy..."
kubectl apply -f "$K3S_DIR/monitoring/alloy/"
echo "  - Deploying Grafana..."
kubectl apply -f "$K3S_DIR/monitoring/grafana/"
echo ""

# Deploy applications
echo "Deploying applications..."
kubectl apply -f "$K3S_DIR/apps/point-integration-service/"
kubectl apply -f "$K3S_DIR/apps/point-web/"
kubectl apply -f "$K3S_DIR/apps/point-backoffice/"
kubectl apply -f "$K3S_DIR/apps/drupal/"
echo ""

# Deploy Nginx reverse proxy
echo "Deploying Nginx reverse proxy..."
kubectl apply -f "$K3S_DIR/ingress/nginx-configmap.yaml"
kubectl apply -f "$K3S_DIR/ingress/nginx-deployment.yaml"
kubectl apply -f "$K3S_DIR/ingress/nginx-service.yaml"
echo ""

# Wait for Nginx to be ready
echo "Waiting for Nginx to be ready..."
kubectl wait --for=condition=ready pod -l app=nginx -n point --timeout=60s || echo "⚠️  Nginx not ready yet (this is OK if backend services aren't running)"
echo ""

# Deploy ingress (optional - comment out if using NodePort)
# echo "Deploying ingress..."
 kubectl apply -f "$K3S_DIR/ingress/ingress.yaml"


echo "========================================="
echo "Deployment Complete!"
echo "========================================="
echo ""
echo "Checking deployment status..."
kubectl get pods -n point
echo ""
echo "Services:"
kubectl get services -n point
echo ""
echo "========================================="
echo "Access URLs (via HTTPS Reverse Proxy):"
echo "========================================="
echo "Main Entry Point:        https://localhost (port 443)"
echo ""
echo "Services (via reverse proxy):"
echo "  Point Web:             https://localhost/"
echo "  Point Backoffice:      https://localhost/backoffice"
echo "  Integration API:       https://localhost/api"
echo "  Keycloak:              https://localhost/auth/"
echo "  Grafana:               https://localhost/grafana"
echo "  Prometheus:            https://localhost/prometheus"
echo ""
echo "Direct NodePort Access (if needed):"
echo "  Point Web:             http://localhost:30000"
echo "  Point Backoffice:      http://localhost:30001"
echo "  Integration API:       http://localhost:30081"
echo "  Keycloak:              http://localhost:30180"
echo "  Grafana:               http://localhost:30002"
echo "  Prometheus:            http://localhost:30090"
echo ""
echo "Default credentials:"
echo "  Keycloak:  admin / admin"
echo "  Grafana:   admin / admin123"
echo ""
echo "To view logs:"
echo "  kubectl logs -f deployment/<service-name> -n point"
echo ""
echo "To check status:"
echo "  kubectl get pods -n point"
echo "  kubectl get services -n point"
echo ""
echo "To update configurations and restart services:"
echo "  ./deploy/k3s/scripts/update-configs.sh --help"
echo "  ./deploy/k3s/scripts/update-configs.sh --nginx      # Update Nginx config"
echo "  ./deploy/k3s/scripts/update-configs.sh --apps       # Restart apps"
echo ""

