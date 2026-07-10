#!/bin/bash

# =============================================================================
# Deploy Grafana Alloy for Log Scraping
# =============================================================================
# This script deploys Grafana Alloy to scrape logs from Keycloak and
# point-integration-service and send them to Loki
# =============================================================================

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Helper functions
print_step() {
    echo -e "${BLUE}==>${NC} ${GREEN}$1${NC}"
}

print_info() {
    echo -e "${BLUE}ℹ${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}⚠${NC} $1"
}

print_error() {
    echo -e "${RED}✗${NC} $1"
}

print_success() {
    echo -e "${GREEN}✓${NC} $1"
}

# Get script directory
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
K8S_DIR="$(dirname "$SCRIPT_DIR")"

echo ""
echo "╔════════════════════════════════════════════════════════════════╗"
echo "║         Grafana Alloy Deployment for Log Scraping             ║"
echo "╚════════════════════════════════════════════════════════════════╝"
echo ""

# Check if kubectl is available
if ! command -v kubectl &> /dev/null; then
    print_error "kubectl is not installed or not in PATH"
    exit 1
fi

# Check if cluster is accessible
if ! kubectl cluster-info &> /dev/null; then
    print_error "Cannot connect to Kubernetes cluster"
    exit 1
fi

print_success "kubectl is available"
print_success "Kubernetes cluster is accessible"
echo ""

# Step 1: Deploy RBAC
print_step "Step 1/4: Deploying Alloy RBAC..."
kubectl apply -f "$K8S_DIR/monitoring/alloy/rbac.yaml"
print_success "RBAC deployed"
echo ""

# Step 2: Deploy ConfigMap
print_step "Step 2/4: Deploying Alloy ConfigMap..."
kubectl apply -f "$K8S_DIR/monitoring/alloy/configmap.yaml"
print_success "ConfigMap deployed"
echo ""

# Step 3: Deploy Service
print_step "Step 3/4: Deploying Alloy Service..."
kubectl apply -f "$K8S_DIR/monitoring/alloy/service.yaml"
print_success "Service deployed"
echo ""

# Step 4: Deploy DaemonSet
print_step "Step 4/4: Deploying Alloy DaemonSet..."
kubectl apply -f "$K8S_DIR/monitoring/alloy/daemonset.yaml"
print_success "DaemonSet deployed"
echo ""

# Wait for Alloy to be ready
print_step "Waiting for Alloy pods to be ready..."
kubectl wait --for=condition=ready pod -l app=alloy -n point --timeout=120s || {
    print_warning "Alloy pods are taking longer than expected to start"
    print_info "You can check the status with: kubectl get pods -n point -l app=alloy"
}
echo ""

# Show status
print_step "Deployment Status:"
echo ""
kubectl get pods -n point -l app=alloy
echo ""
kubectl get svc -n point -l app=alloy
echo ""

# Show logs
print_step "Recent Alloy logs:"
echo ""
kubectl logs -n point -l app=alloy --tail=20 || print_warning "Could not fetch logs yet"
echo ""

# Verification steps
print_step "Verification:"
echo ""
print_info "1. Check Alloy is running:"
echo "   kubectl get pods -n point -l app=alloy"
echo ""
print_info "2. View Alloy logs:"
echo "   kubectl logs -n point -l app=alloy -f"
echo ""
print_info "3. Check Alloy metrics:"
echo "   kubectl port-forward -n point svc/alloy 12345:12345"
echo "   curl http://localhost:12345/metrics"
echo ""
print_info "4. Query logs in Grafana:"
echo "   - Keycloak logs: {app=\"keycloak\"}"
echo "   - Integration service logs: {app=\"point-integration-service\"}"
echo "   - Error logs: {app=~\"keycloak|point-integration-service\", level=\"ERROR\"}"
echo ""

print_success "Grafana Alloy deployment complete!"
echo ""
print_info "Alloy is now scraping logs from Keycloak and point-integration-service"
print_info "Logs are being sent to Loki and can be viewed in Grafana"
echo ""

