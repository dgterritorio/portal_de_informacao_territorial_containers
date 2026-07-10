#!/bin/bash

# =============================================================================
# Verify Grafana Alloy Log Scraping
# =============================================================================
# This script verifies that Grafana Alloy is properly scraping logs from
# Keycloak and point-integration-service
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

echo ""
echo "╔════════════════════════════════════════════════════════════════╗"
echo "║         Grafana Alloy Verification                            ║"
echo "╚════════════════════════════════════════════════════════════════╝"
echo ""

# Check 1: Alloy pods are running
print_step "Check 1: Verifying Alloy pods are running..."
if kubectl get pods -n point -l app=alloy | grep -q "Running"; then
    print_success "Alloy pods are running"
    kubectl get pods -n point -l app=alloy
else
    print_error "Alloy pods are not running"
    kubectl get pods -n point -l app=alloy
    exit 1
fi
echo ""

# Check 2: Alloy service is available
print_step "Check 2: Verifying Alloy service..."
if kubectl get svc -n point alloy &> /dev/null; then
    print_success "Alloy service exists"
    kubectl get svc -n point alloy
else
    print_error "Alloy service not found"
    exit 1
fi
echo ""

# Check 3: Check Alloy logs for errors
print_step "Check 3: Checking Alloy logs for errors..."
ALLOY_LOGS=$(kubectl logs -n point -l app=alloy --tail=50 2>&1 || echo "")
if echo "$ALLOY_LOGS" | grep -qi "error"; then
    print_warning "Found errors in Alloy logs:"
    echo "$ALLOY_LOGS" | grep -i "error"
else
    print_success "No errors found in recent Alloy logs"
fi
echo ""

# Check 4: Verify Alloy is discovering targets
print_step "Check 4: Checking if Alloy is discovering targets..."
if echo "$ALLOY_LOGS" | grep -qi "discovery"; then
    print_success "Alloy is performing service discovery"
else
    print_warning "No service discovery logs found"
fi
echo ""

# Check 5: Verify target pods exist
print_step "Check 5: Verifying target pods exist..."
echo ""
print_info "Checking for Keycloak pod..."
if kubectl get pods -n point -l app=keycloak | grep -q "Running"; then
    print_success "Keycloak pod is running"
else
    print_warning "Keycloak pod is not running"
fi

print_info "Checking for point-integration-service pod..."
if kubectl get pods -n point -l app=point-integration-service | grep -q "Running"; then
    print_success "point-integration-service pod is running"
else
    print_warning "point-integration-service pod is not running"
fi
echo ""

# Check 6: Verify Loki is accessible
print_step "Check 6: Verifying Loki is accessible..."
if kubectl get svc -n point loki &> /dev/null; then
    print_success "Loki service exists"
    
    # Try to check if Loki is ready
    LOKI_POD=$(kubectl get pods -n point -l app=loki -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || echo "")
    if [ -n "$LOKI_POD" ]; then
        if kubectl exec -n point "$LOKI_POD" -- wget -q -O- http://localhost:3100/ready 2>/dev/null | grep -q "ready"; then
            print_success "Loki is ready to receive logs"
        else
            print_warning "Loki may not be ready yet"
        fi
    fi
else
    print_error "Loki service not found"
fi
echo ""

# Check 7: Show Alloy configuration
print_step "Check 7: Alloy configuration summary..."
echo ""
print_info "Target applications: keycloak, point-integration-service"
print_info "Loki endpoint: http://loki:3100/loki/api/v1/push"
print_info "Metrics endpoint: http://alloy:12345/metrics"
echo ""

# Check 8: Show sample queries
print_step "Sample LogQL queries for Grafana:"
echo ""
echo "  1. All Keycloak logs:"
echo "     {app=\"keycloak\"}"
echo ""
echo "  2. All point-integration-service logs:"
echo "     {app=\"point-integration-service\"}"
echo ""
echo "  3. Error logs from both services:"
echo "     {app=~\"keycloak|point-integration-service\", level=\"ERROR\"}"
echo ""
echo "  4. Logs from specific logger:"
echo "     {app=\"point-integration-service\", logger=~\".*Controller\"}"
echo ""

# Summary
print_step "Summary:"
echo ""
print_info "To view live Alloy logs:"
echo "  kubectl logs -n point -l app=alloy -f"
echo ""
print_info "To access Alloy metrics:"
echo "  kubectl port-forward -n point svc/alloy 12345:12345"
echo "  curl http://localhost:12345/metrics"
echo ""
print_info "To query logs in Grafana:"
echo "  1. Access Grafana dashboard"
echo "  2. Go to Explore"
echo "  3. Select Loki datasource"
echo "  4. Use the LogQL queries shown above"
echo ""

print_success "Verification complete!"
echo ""

