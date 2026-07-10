#!/bin/bash

# PoInT Platform - Deploy with Kustomize
# This script deploys all PoInT services using kustomize

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
K3S_DIR="$(dirname "$SCRIPT_DIR")"

echo "========================================="
echo "PoInT Platform - Kustomize Deployment"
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

# Deploy using kustomize
echo "Deploying with kustomize..."
kubectl apply -k "$K3S_DIR"
echo ""

# Wait for critical services
echo "Waiting for databases to be ready..."
kubectl wait --for=condition=ready pod -l app=postgres -n point --timeout=300s || true
kubectl wait --for=condition=ready pod -l app=redis -n point --timeout=300s || true
echo ""

echo "Waiting for Keycloak to be ready..."
kubectl wait --for=condition=ready pod -l app=keycloak -n point --timeout=300s || true
echo ""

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
echo "Access URLs (NodePort):"
echo "========================================="
echo "Point Web:               http://localhost:30000"
echo "Point Backoffice:        http://localhost:30001"
echo "Point Integration API:   http://localhost:30081"
echo "Keycloak:                http://localhost:30180"
echo "Grafana:                 http://localhost:30002"
echo "Prometheus:              http://localhost:30090"
echo ""
echo "Default credentials:"
echo "  Keycloak:  admin / admin"
echo "  Grafana:   admin / admin123"
echo ""

