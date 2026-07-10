#!/bin/bash

# PoInT Platform - Deploy Intelligence Service (PRD - self-contained)
# Deploys all dependencies: PVC, secrets, configmaps, and the app itself.
#
# PRD: PostgreSQL runs on metal (192.168.2.39) instead of in the k3s cluster.
# The siteindex database and indexer user are created by setup-postgres-metal.sh.

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
K3S_DIR="$(dirname "$SCRIPT_DIR")"

# Metal PostgreSQL configuration
PG_HOST="192.168.2.39"
PG_PORT="5432"
PG_USER="indexer"

echo "========================================="
echo "PoInT Platform - Intelligence Deployment"
echo "Environment: PRD"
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

# Verify metal PostgreSQL connectivity
# PRD runs PostgreSQL on bare metal at 192.168.2.39 — no in-cluster DB deployment needed.
echo "Verifying metal PostgreSQL connectivity at ${PG_HOST}:${PG_PORT}..."
kubectl run pg-intelligence-check --image=pgvector/pgvector:pg16 --restart=Never --rm -i --quiet -- \
    pg_isready -h "$PG_HOST" -p "$PG_PORT" -U "$PG_USER" 2>/dev/null && \
    echo "✓ PostgreSQL at ${PG_HOST}:${PG_PORT} is accepting connections" || \
    { echo "Error: Cannot reach PostgreSQL at ${PG_HOST}:${PG_PORT}. Run setup-postgres-metal.sh first."; exit 1; }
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

