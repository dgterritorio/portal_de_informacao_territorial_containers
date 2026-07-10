#!/bin/bash

# PoInT Platform - Deploy All Services to k3s (PRD Environment)
# This script deploys all PoInT services to a k3s cluster.
# PRD: PostgreSQL runs on metal (192.168.2.39), not in the k3s cluster.

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
K3S_DIR="$(dirname "$SCRIPT_DIR")"

# PRD: PostgreSQL on metal configuration
POSTGRES_HOST="192.168.2.39"
POSTGRES_PORT="5432"

echo "========================================="
echo "PoInT Platform - k3s Deployment (PRD)"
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

# PRD: Verify PostgreSQL on metal is reachable
echo "Checking PostgreSQL on metal (${POSTGRES_HOST}:${POSTGRES_PORT})..."
if pg_isready -h "$POSTGRES_HOST" -p "$POSTGRES_PORT" &> /dev/null; then
    echo "✓ PostgreSQL on metal is reachable"
elif nc -z "$POSTGRES_HOST" "$POSTGRES_PORT" 2>/dev/null; then
    echo "✓ PostgreSQL port is open on ${POSTGRES_HOST}:${POSTGRES_PORT}"
else
    echo "⚠️  WARNING: Cannot reach PostgreSQL at ${POSTGRES_HOST}:${POSTGRES_PORT}"
    echo "   Make sure PostgreSQL is running on the metal host before proceeding."
    echo "   Run ./scripts/setup-postgres-metal.sh on the metal host first."
    read -p "Continue anyway? (y/N): " -n 1 -r
    echo ""
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        echo "Aborted."
        exit 1
    fi
fi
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

# PRD: Deploy only Redis (PostgreSQL runs on metal)
echo "Deploying databases (Redis only — PostgreSQL runs on metal)..."
kubectl apply -f "$K3S_DIR/database/redis/"
echo ""

# Wait for Redis to be ready
echo "Waiting for Redis to be ready..."
kubectl wait --for=condition=ready pod -l app=redis -n point --timeout=300s
echo "✓ Redis is ready"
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
echo "  - Applying Promtail RBAC..."
kubectl apply -f "$K3S_DIR/monitoring/promtail/rbac.yaml"
echo "  - Deploying Promtail..."
kubectl apply -f "$K3S_DIR/monitoring/promtail/"
echo "  - Deploying Grafana..."
kubectl apply -f "$K3S_DIR/monitoring/grafana/"
echo "  - Deploying Umami..."
kubectl apply -f "$K3S_DIR/monitoring/umami/"
echo ""

# Deploy applications
echo "Deploying applications..."
kubectl apply -f "$K3S_DIR/apps/point-integration-service/"
kubectl apply -f "$K3S_DIR/apps/point-web/"
kubectl apply -f "$K3S_DIR/apps/point-backoffice/"
kubectl apply -f "$K3S_DIR/apps/point-intelligence/"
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

# Deploy ingress
kubectl apply -f "$K3S_DIR/ingress/ingress.yaml"


echo "========================================="
echo "Deployment Complete! (PRD)"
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
echo "Main Entry Point:        https://point.dgterritorio.gov.pt"
echo ""
echo "Services (via reverse proxy):"
echo "  Point Web:             https://point.dgterritorio.gov.pt/"
echo "  Point Backoffice:      https://point.dgterritorio.gov.pt/backoffice"
echo "  Integration API:       https://point.dgterritorio.gov.pt/api"
echo "  Keycloak:              https://point.dgterritorio.gov.pt/auth/"
echo "  Grafana:               https://point.dgterritorio.gov.pt/grafana"
echo "  Prometheus:            https://point.dgterritorio.gov.pt/prometheus"
echo "  Umami:                 https://point.dgterritorio.gov.pt/umami"
echo ""
echo "PostgreSQL on metal:"
echo "  Host:                  ${POSTGRES_HOST}:${POSTGRES_PORT}"
echo "  Databases:             point, keycloak, umami, siteindex"
echo ""
echo "To view logs:"
echo "  kubectl logs -f deployment/<service-name> -n point"
echo ""
echo "To check status:"
echo "  kubectl get pods -n point"
echo "  kubectl get services -n point"
echo ""

