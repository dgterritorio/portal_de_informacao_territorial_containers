#!/bin/bash

# PoInT Platform - Deploy Infrastructure Only
# This script deploys only infrastructure services (databases, monitoring, auth)

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
K3S_DIR="$(dirname "$SCRIPT_DIR")"

echo "========================================="
echo "PoInT Platform - Infrastructure Deployment"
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

# Deploy base resources
echo "Deploying base resources..."
kubectl apply -f "$K3S_DIR/base/secrets/secrets.yaml"
kubectl apply -f "$K3S_DIR/base/configmaps/postgres-init.yaml"
kubectl apply -f "$K3S_DIR/base/storage/persistent-volumes.yaml"
echo ""

# Deploy databases
echo "Deploying databases..."
kubectl apply -f "$K3S_DIR/database/postgres/"
kubectl apply -f "$K3S_DIR/database/redis/"
kubectl apply -f "$K3S_DIR/database/point-intelligence-db/"
echo ""

# Wait for databases to be ready
echo "Waiting for databases to be ready..."
kubectl wait --for=condition=ready pod -l app=postgres -n point --timeout=300s
kubectl wait --for=condition=ready pod -l app=redis -n point --timeout=300s
kubectl wait --for=condition=ready pod -l app=point-intelligence-db -n point --timeout=300s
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
echo "  - Applying Promtail RBAC..."
kubectl apply -f "$K3S_DIR/monitoring/promtail/rbac.yaml"
echo "  - Deploying Promtail..."
kubectl apply -f "$K3S_DIR/monitoring/promtail/"
echo "  - Deploying Grafana..."
kubectl apply -f "$K3S_DIR/monitoring/grafana/"
echo ""

echo "========================================="
echo "Infrastructure Deployment Complete!"
echo "========================================="
echo ""
echo "Checking deployment status..."
kubectl get pods -n point
echo ""
echo "Services:"
kubectl get services -n point
echo ""

