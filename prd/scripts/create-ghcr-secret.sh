#!/bin/bash

# =============================================================================
# Create GitHub Container Registry (GHCR) Authentication Secret
# =============================================================================
# This script creates a Kubernetes secret for authenticating with GitHub
# Container Registry (ghcr.io) to pull private Docker images.
#
# Prerequisites:
#   1. GitHub Personal Access Token (PAT) with 'read:packages' scope
#   2. kubectl configured to access your cluster
#
# Usage:
#   ./create-ghcr-secret.sh
#
# Or with environment variables:
#   GITHUB_USERNAME=your-username GITHUB_TOKEN=your-token ./create-ghcr-secret.sh
# =============================================================================

set -e

NAMESPACE="point"
SECRET_NAME="ghcr-secret"

echo "=============================================="
echo "  GitHub Container Registry Secret Setup"
echo "=============================================="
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
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        echo "❌ Aborted. Keeping existing secret."
        exit 0
    fi
    echo "🗑️  Deleting existing secret..."
    kubectl delete secret "$SECRET_NAME" -n "$NAMESPACE"
    echo "✅ Existing secret deleted"
    echo ""
fi

# Get GitHub credentials
if [ -z "$GITHUB_USERNAME" ]; then
    echo "Enter your GitHub username:"
    read -r GITHUB_USERNAME
fi

if [ -z "$GITHUB_TOKEN" ]; then
    echo ""
    echo "Enter your GitHub Personal Access Token (PAT):"
    echo "  - Go to: https://github.com/settings/tokens"
    echo "  - Click 'Generate new token (classic)'"
    echo "  - Select scope: 'read:packages'"
    echo "  - Copy the token"
    echo ""
    read -rs GITHUB_TOKEN
    echo ""
fi

# Validate inputs
if [ -z "$GITHUB_USERNAME" ] || [ -z "$GITHUB_TOKEN" ]; then
    echo "❌ Error: GitHub username and token are required"
    exit 1
fi

echo "🔐 Creating Kubernetes secret for GHCR authentication..."
echo ""

# Create the secret
kubectl create secret docker-registry "$SECRET_NAME" \
  --docker-server=ghcr.io \
  --docker-username="$GITHUB_USERNAME" \
  --docker-password="$GITHUB_TOKEN" \
  --docker-email="$GITHUB_USERNAME@users.noreply.github.com" \
  -n "$NAMESPACE"

echo "✅ Secret created successfully!"
echo ""

# Verify secret
echo "📋 Secret details:"
kubectl get secret "$SECRET_NAME" -n "$NAMESPACE"
echo ""

echo "=============================================="
echo "  Secret Setup Complete!"
echo "=============================================="
echo ""
echo "Next Steps:"
echo ""
echo "1. The secret has been created in namespace '$NAMESPACE'"
echo ""
echo "2. Update your deployments to use this secret by adding:"
echo "   spec:"
echo "     template:"
echo "       spec:"
echo "         imagePullSecrets:"
echo "         - name: $SECRET_NAME"
echo ""
echo "3. Or run the update script to patch all deployments:"
echo "   ./deploy/k3s/scripts/patch-image-pull-secrets.sh"
echo ""
echo "4. Restart deployments to pull images:"
echo "   kubectl rollout restart deployment/point-web -n point"
echo "   kubectl rollout restart deployment/point-backoffice -n point"
echo "   kubectl rollout restart deployment/point-integration-service -n point"
echo ""

