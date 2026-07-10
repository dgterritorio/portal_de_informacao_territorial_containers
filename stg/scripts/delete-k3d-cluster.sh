#!/bin/bash

# PoInT Platform - Delete k3d Cluster
# This script deletes the k3d cluster and cleans up resources

set -e

CLUSTER_NAME="${1:-point}"

echo "========================================="
echo "PoInT Platform - k3d Cluster Deletion"
echo "========================================="
echo ""
echo "Cluster name: $CLUSTER_NAME"
echo ""

# Check if k3d is installed
if ! command -v k3d &> /dev/null; then
    echo "Error: k3d is not installed"
    exit 1
fi

# Check if cluster exists
if ! k3d cluster list | grep -q "^$CLUSTER_NAME"; then
    echo "Error: Cluster '$CLUSTER_NAME' does not exist"
    echo ""
    echo "Available clusters:"
    k3d cluster list
    exit 1
fi

echo "WARNING: This will delete the cluster and all data!"
echo ""
read -p "Are you sure you want to delete cluster '$CLUSTER_NAME'? (yes/no): " -r
echo ""

if [[ ! $REPLY =~ ^[Yy][Ee][Ss]$ ]]; then
    echo "Deletion cancelled"
    exit 0
fi

# Delete cluster
echo "Deleting cluster..."
k3d cluster delete "$CLUSTER_NAME"

# Clean up storage directory
STORAGE_DIR="/tmp/k3d-$CLUSTER_NAME-storage"
if [ -d "$STORAGE_DIR" ]; then
    echo ""
    read -p "Delete storage directory $STORAGE_DIR? (yes/no): " -r
    echo ""
    if [[ $REPLY =~ ^[Yy][Ee][Ss]$ ]]; then
        rm -rf "$STORAGE_DIR"
        echo "Storage directory deleted"
    fi
fi

echo ""
echo "========================================="
echo "Cluster Deleted Successfully!"
echo "========================================="
echo ""
echo "To create a new cluster:"
echo "  ./scripts/create-k3d-cluster.sh"
echo ""

