#!/bin/bash

# PoInT Platform - Stop k3s Deployment
# This script stops all PoInT resources by scaling deployments to 0 replicas
# Data and configurations are preserved and can be restarted with start.sh
#
# Usage:
#   ./stop.sh           - Stop with confirmation prompt
#   ./stop.sh --force   - Stop without confirmation

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
K3S_DIR="$(dirname "$SCRIPT_DIR")"

# Parse arguments
FORCE=false
if [[ "$1" == "--force" ]] || [[ "$1" == "-f" ]]; then
    FORCE=true
fi

echo "========================================="
echo "PoInT Platform - Stop All Services"
echo "========================================="
echo ""
echo "This will scale down all deployments to 0 replicas."
echo "All data and configurations will be preserved."
echo ""

# Ask for confirmation unless --force is used
if [[ "$FORCE" == false ]]; then
    read -p "Are you sure you want to continue? (yes/no): " -r
    echo ""

    if [[ ! $REPLY =~ ^[Yy][Ee][Ss]$ ]]; then
        echo "Stop cancelled."
        exit 0
    fi
fi

# Check if kubectl is available
if ! command -v kubectl &> /dev/null; then
    echo "Error: kubectl is not installed or not in PATH"
    exit 1
fi

echo "Stopping all deployments in the 'point' namespace..."
echo ""

# Scale down all deployments to 0 replicas
echo "Scaling down applications..."
kubectl scale deployment --all --replicas=0 -n point

echo ""
echo "Stopping DaemonSets (Promtail)..."
kubectl delete daemonset promtail -n point --ignore-not-found=true

echo ""
echo "========================================="
echo "Stop Complete!"
echo "========================================="
echo ""
echo "All PoInT services have been stopped."
echo "To restart, run: ./scripts/start.sh"
echo ""

