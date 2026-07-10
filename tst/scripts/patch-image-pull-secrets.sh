#!/bin/bash

# =============================================================================
# Patch Deployments with Image Pull Secrets
# =============================================================================
# This script patches all application deployments to use the GHCR secret
# for pulling private Docker images.
#
# Prerequisites:
#   - GHCR secret must exist (run create-ghcr-secret.sh first)
#
# Usage:
#   ./patch-image-pull-secrets.sh
# =============================================================================

set -e

NAMESPACE="point"
SECRET_NAME="ghcr-secret"

echo "=============================================="
echo "  Patching Deployments with Image Pull Secret"
echo "=============================================="
echo ""

# Check if secret exists
if ! kubectl get secret "$SECRET_NAME" -n "$NAMESPACE" &> /dev/null; then
    echo "❌ Error: Secret '$SECRET_NAME' not found in namespace '$NAMESPACE'"
    echo ""
    echo "Please create the secret first:"
    echo "  ./deploy/k3s/scripts/create-ghcr-secret.sh"
    echo ""
    exit 1
fi

echo "✅ Secret '$SECRET_NAME' found"
echo ""

# List of deployments to patch
DEPLOYMENTS=(
    "point-web"
    "point-backoffice"
    "point-integration-service"
    "drupal"
    "keycloak"
    "umami"
)

echo "📝 Patching deployments..."
echo ""

for deployment in "${DEPLOYMENTS[@]}"; do
    if kubectl get deployment "$deployment" -n "$NAMESPACE" &> /dev/null; then
        echo "  Patching: $deployment"
        
        kubectl patch deployment "$deployment" -n "$NAMESPACE" -p '{
          "spec": {
            "template": {
              "spec": {
                "imagePullSecrets": [
                  {
                    "name": "'"$SECRET_NAME"'"
                  }
                ]
              }
            }
          }
        }'
        
        echo "  ✅ $deployment patched"
    else
        echo "  ⚠️  Deployment '$deployment' not found, skipping"
    fi
    echo ""
done

echo "=============================================="
echo "  Patching Complete!"
echo "=============================================="
echo ""
echo "The deployments will automatically restart and pull images"
echo "using the GHCR credentials."
echo ""
echo "Monitor the rollout:"
echo "  kubectl get pods -n $NAMESPACE -w"
echo ""
echo "Check pod status:"
echo "  kubectl get pods -n $NAMESPACE"
echo ""

