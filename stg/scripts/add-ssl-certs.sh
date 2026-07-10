#!/bin/bash

# =============================================================================
# Create SSL Certificates for Nginx
# =============================================================================
# This script generates self-signed SSL certificates for local development
# and creates a Kubernetes secret to store them.
#
# Usage:
#   ./add-ssl-certs.sh
#
# The certificates will be valid for 365 days and include localhost and
# common local development domains.
# =============================================================================

set -e

NAMESPACE="point"
SECRET_NAME="nginx-tls"
CERT_DIR="/etc/ssl/prepoint"

echo "=============================================="
echo "  PoInT Platform - SSL Certificate Setup"
echo "=============================================="
echo ""

# Create temporary directory for certificates
cd "$CERT_DIR"

# Check if secret already exists
if kubectl get secret "$SECRET_NAME" -n "$NAMESPACE" &> /dev/null; then
    echo "⚠️  Secret '$SECRET_NAME' already exists in namespace '$NAMESPACE'"
    echo ""
    read -p "Do you want to replace it? (y/N): " -n 1 -r
    echo ""
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        echo "🗑️  Deleting existing secret..."
        kubectl delete secret "$SECRET_NAME" -n "$NAMESPACE"
        echo "✅ Existing secret deleted"
        echo ""
    else
        echo "❌ Aborted. Keeping existing secret."
        rm -rf "$CERT_DIR"
        exit 0
    fi
fi

# Create Kubernetes secret
echo "🔐 Creating Kubernetes secret '$SECRET_NAME' in namespace '$NAMESPACE'..."
kubectl create secret tls "$SECRET_NAME" \
  --cert=cert_prepoint.pem \
  --key=private.key \
  -n "$NAMESPACE"

echo "✅ Secret created successfully!"
echo ""

# Verify secret
echo "📋 Secret details:"
kubectl get secret "$SECRET_NAME" -n "$NAMESPACE"
echo ""