#!/bin/bash

# =============================================================================
# Create SSL TLS Secret for Nginx (PRD Environment)
# =============================================================================
# This script creates a Kubernetes TLS secret from the real CA certificates
# already present on the VM for the production domain point.dgterritorio.gov.pt.
#
# PRD: Uses real CA certificates from /home/idryl/cert/ instead of self-signed.
#
# Usage:
#   ./add-ssl-certs.sh
#
# Expected certificate files on the VM:
#   /home/idryl/cert/certificado.pem  — Full certificate chain
#   /home/idryl/cert/private.pem      — Private key
# =============================================================================

set -e

NAMESPACE="point"
SECRET_NAME="nginx-tls"
CERT_FILE="/home/idryl/cert/certificado.pem"
KEY_FILE="/home/idryl/cert/private.pem"

echo "=============================================="
echo "  PoInT Platform - SSL Certificate Setup (PRD)"
echo "=============================================="
echo ""

# Verify certificate files exist
if [ ! -f "$CERT_FILE" ]; then
    echo "❌ ERROR: Certificate file not found: $CERT_FILE"
    echo "   Ensure the real CA certificate is in place on the VM."
    exit 1
fi

if [ ! -f "$KEY_FILE" ]; then
    echo "❌ ERROR: Private key file not found: $KEY_FILE"
    echo "   Ensure the real CA private key is in place on the VM."
    exit 1
fi

echo "✓ Certificate file found: $CERT_FILE"
echo "✓ Private key file found: $KEY_FILE"
echo ""

# Ensure namespace exists (idempotent — creates if missing, no-op if exists)
kubectl create namespace "$NAMESPACE" --dry-run=client -o yaml | kubectl apply -f -
echo "✓ Namespace '$NAMESPACE' ensured"
echo ""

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
        exit 0
    fi
fi

# Create Kubernetes secret from real CA certificates
echo "🔐 Creating Kubernetes TLS secret '$SECRET_NAME' from real CA certificates..."
kubectl create secret tls "$SECRET_NAME" \
  --cert="$CERT_FILE" \
  --key="$KEY_FILE" \
  -n "$NAMESPACE"

echo "✅ TLS secret created successfully!"
echo ""

# Verify secret
echo "📋 Secret details:"
kubectl get secret "$SECRET_NAME" -n "$NAMESPACE"
echo ""

# Verify certificate details
echo "📋 Certificate details:"
openssl x509 -in "$CERT_FILE" -noout -subject -dates -issuer 2>/dev/null || echo "   (openssl not available for verification)"
echo ""