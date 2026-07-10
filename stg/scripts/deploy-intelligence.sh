#!/bin/bash

# PoInT Platform - Deploy Intelligence Service (self-contained)
# Deploys all dependencies: PVC, secrets, configmaps, database, and the app itself.

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
K3S_DIR="$(dirname "$SCRIPT_DIR")"

echo "========================================="
echo "PoInT Platform - Intelligence Deployment"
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

# Deploy PVC (crawler-pgdata)
echo "Deploying persistent volume claim..."
kubectl apply -f "$K3S_DIR/base/storage/persistent-volumes.yaml"
echo ""

# Deploy secrets
echo "Deploying secrets..."
kubectl apply -f "$K3S_DIR/base/secrets/secrets.yaml"
echo ""

# Deploy database configmap (init SQL) and database
echo "Deploying point-intelligence-db..."
kubectl apply -f "$K3S_DIR/database/point-intelligence-db/"
echo ""

# Wait for the database to be ready
echo "Waiting for point-intelligence-db to be ready..."
kubectl wait --for=condition=ready pod -l app=point-intelligence-db -n point --timeout=300s
echo "✓ point-intelligence-db is ready"
echo ""

# Deploy app configmap and application
echo "Deploying point-intelligence..."
kubectl apply -f "$K3S_DIR/apps/point-intelligence/"
echo ""

# Rollout restart
echo "Restarting point-intelligence deployment..."
kubectl rollout restart deployment/point-intelligence -n point
echo ""

# Wait for rollout
echo "Waiting for rollout to complete..."
kubectl rollout status deployment/point-intelligence -n point --timeout=120s
echo ""

echo "========================================="
echo "Intelligence Deployment Complete!"
echo "========================================="
echo ""
echo "Checking deployment status..."
kubectl get pods -n point -l app=point-intelligence
echo ""
echo "Services:"
kubectl get services -n point -l app=point-intelligence
echo ""

