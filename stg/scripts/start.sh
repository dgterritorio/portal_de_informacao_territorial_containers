#!/bin/bash

# PoInT Platform - Start k3s Deployment
# This script restarts all PoInT resources by reapplying the kustomization

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
K3S_DIR="$(dirname "$SCRIPT_DIR")"

echo "========================================="
echo "PoInT Platform - Start All Services"
echo "========================================="
echo ""

# Check if kubectl is available
if ! command -v kubectl &> /dev/null; then
    echo "Error: kubectl is not installed or not in PATH"
    exit 1
fi

echo "Starting all PoInT services..."
echo ""

# Apply the kustomization to restore all resources
cd "$K3S_DIR"
kubectl apply -k .

echo ""
echo "Waiting for pods to start..."
sleep 5

echo ""
echo "Current pod status:"
kubectl get pods -n point

echo ""
echo "========================================="
echo "Start Complete!"
echo "========================================="
echo ""
echo "All PoInT services are starting up."
echo "Monitor status with: kubectl get pods -n point -w"
echo ""

