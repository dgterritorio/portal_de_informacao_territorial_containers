#!/bin/bash

# PoInT Platform - Force Drupal Reinstall (TST)
# Clears the installation marker and drops all Drupal DB tables,
# then restarts the pod so the entrypoint runs a fresh site-install.

set -e

NAMESPACE="point"
DEPLOYMENT="drupal"
MARKER="/var/www/html/web/sites/default/files/.drupal_installed"

echo "========================================="
echo "PoInT Platform - Force Drupal Reinstall"
echo "Environment: TST"
echo "========================================="
echo ""
echo "WARNING: This will DROP all Drupal database tables and reinstall"
echo "Drupal from scratch. All content will be permanently lost."
echo ""
read -p "Are you sure you want to continue? (yes/no): " -r
echo ""

if [[ ! $REPLY =~ ^[Yy][Ee][Ss]$ ]]; then
    echo "Reinstall cancelled."
    exit 0
fi

# Check kubectl is available
if ! command -v kubectl &> /dev/null; then
    echo "Error: kubectl is not installed or not in PATH"
    exit 1
fi

# Get the running pod name
POD=$(kubectl get pod -n "$NAMESPACE" -l app="$DEPLOYMENT" -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)
if [ -z "$POD" ]; then
    echo "Error: No running Drupal pod found in namespace '$NAMESPACE'"
    exit 1
fi
echo "Found pod: $POD"
echo ""

# Remove the installation marker file
echo "Removing .drupal_installed marker..."
kubectl exec -n "$NAMESPACE" "$POD" -- rm -f "$MARKER"
echo "✓ Marker removed"

# Drop all Drupal database tables so the DB-based guard also triggers reinstall
# Use psql directly in the postgres pod to avoid drush needing settings.php
echo "Dropping Drupal database tables..."
PG_POD=$(kubectl get pod -n "$NAMESPACE" -l app=postgres -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)
if [ -z "$PG_POD" ]; then
    echo "Error: No running postgres pod found in namespace '$NAMESPACE'"
    exit 1
fi
kubectl exec -n "$NAMESPACE" "$PG_POD" -- psql -U postgres -d drupal -c "DROP SCHEMA public CASCADE; CREATE SCHEMA public; GRANT ALL ON SCHEMA public TO postgres;"
echo "✓ Database tables dropped"

# Restart the deployment to trigger reinstall via the entrypoint
echo "Restarting Drupal deployment..."
kubectl rollout restart deployment/"$DEPLOYMENT" -n "$NAMESPACE"
kubectl rollout status deployment/"$DEPLOYMENT" -n "$NAMESPACE"

echo ""
echo "========================================="
echo "Drupal reinstall triggered successfully."
echo "Monitor progress with:"
echo "  kubectl logs -n $NAMESPACE -l app=$DEPLOYMENT -f"
echo "========================================="
echo ""

