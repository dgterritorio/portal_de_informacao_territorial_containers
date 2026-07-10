#!/bin/bash

# PoInT Platform - Deploy Applications Only
# This script deploys only application services (assumes infrastructure is already running)

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
K3S_DIR="$(dirname "$SCRIPT_DIR")"

echo "========================================="
echo "PoInT Platform - Applications Deployment"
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

# Check if namespace exists
if ! kubectl get namespace point &> /dev/null; then
    echo "Error: Namespace 'point' does not exist. Please run deploy-infra.sh first."
    exit 1
fi

# Deploy base secrets
echo "Deploying base secrets..."
kubectl apply -f "$K3S_DIR/base/secrets/"
echo ""

# Deploy base configmaps
echo "Deploying base configmaps..."
kubectl apply -f "$K3S_DIR/base/configmaps/app-configs.yaml"
echo ""

# Deploy monitoring
echo "Deploying monitoring..."
kubectl apply -f "$K3S_DIR/monitoring/prometheus/"
kubectl apply -f "$K3S_DIR/monitoring/loki/"
kubectl apply -f "$K3S_DIR/monitoring/alloy/"
kubectl apply -f "$K3S_DIR/monitoring/grafana/"
kubectl apply -f "$K3S_DIR/monitoring/umami/"
echo ""

# Deploy applications
echo "Deploying applications..."
kubectl apply -f "$K3S_DIR/apps/point-integration-service/"
kubectl apply -f "$K3S_DIR/apps/point-web/"
kubectl apply -f "$K3S_DIR/apps/point-backoffice/"
kubectl apply -f "$K3S_DIR/apps/point-intelligence/"
#kubectl apply -f "$K3S_DIR/apps/drupal/"
echo ""

# Deploy nginx ingress
echo "Deploying nginx ingress..."
kubectl apply -f "$K3S_DIR/ingress/"
echo ""

# Rollout restart all deployments
echo "Restarting all deployments..."
#kubectl rollout restart deployment/prometheus -n point
kubectl rollout restart deployment/loki -n point
kubectl rollout restart deployment/grafana -n point
kubectl rollout restart deployment/umami -n point
kubectl rollout restart deployment/point-integration-service -n point
kubectl rollout restart deployment/point-web -n point
kubectl rollout restart deployment/point-backoffice -n point
kubectl rollout restart deployment/point-intelligence -n point
#kubectl rollout restart deployment/drupal -n point
kubectl rollout restart deployment/nginx -n point
echo ""

echo "========================================="
echo "Applications Deployment Complete!"
echo "========================================="
echo ""
echo "Checking deployment status..."
kubectl get pods -n point
echo ""
echo "Services:"
kubectl get services -n point
echo ""
echo "========================================="
echo "Access URLs:"
echo "========================================="
echo "Point Web:               https://pointdev.work"
echo "Point Backoffice:        https://pointdev.work/backoffice"
echo "Point Integration API:   https://pointdev.work/api"
echo "Drupal:                  https://pointdev.work/drupal"
echo "Grafana:                 https://pointdev.work/grafana"
echo "Prometheus:              https://pointdev.work/prometheus"
echo "Umami:                   https://pointdev.work/umami"
echo ""

