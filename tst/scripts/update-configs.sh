#!/bin/bash

# =============================================================================
# Update Configurations and Restart Services
# =============================================================================
# This script updates ConfigMaps and Secrets, then restarts the affected
# services to apply the changes.
#
# Usage:
#   ./update-configs.sh [options]
#
# Options:
#   --all              Update all configurations and restart all services
#   --nginx            Update Nginx configuration and restart
#   --postgres         Update PostgreSQL init scripts and restart
#   --secrets          Update secrets and restart affected services
#   --apps             Restart application services only
#   --monitoring       Restart monitoring services only
#   --help             Show this help message
# =============================================================================

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
K3S_DIR="$(dirname "$SCRIPT_DIR")"
NAMESPACE="point"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Helper functions
print_header() {
    echo ""
    echo -e "${BLUE}=========================================${NC}"
    echo -e "${BLUE}  $1${NC}"
    echo -e "${BLUE}=========================================${NC}"
    echo ""
}

print_success() {
    echo -e "${GREEN}✅ $1${NC}"
}

print_warning() {
    echo -e "${YELLOW}⚠️  $1${NC}"
}

print_error() {
    echo -e "${RED}❌ $1${NC}"
}

print_info() {
    echo -e "${BLUE}ℹ️  $1${NC}"
}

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

# Function to update Nginx configuration
update_nginx() {
    print_header "Updating Nginx Configuration"
    
    print_info "Applying Nginx ConfigMap..."
    kubectl apply -f "$K3S_DIR/ingress/nginx-configmap.yaml"
    
    print_info "Restarting Nginx deployment..."
    kubectl rollout restart deployment/nginx -n "$NAMESPACE"
    
    print_info "Waiting for Nginx to be ready..."
    kubectl rollout status deployment/nginx -n "$NAMESPACE" --timeout=60s || print_warning "Nginx rollout timeout (may still be starting)"
    
    print_success "Nginx configuration updated and restarted"
}

# Function to update PostgreSQL configuration
update_postgres() {
    print_header "Updating PostgreSQL Configuration"
    
    print_info "Applying PostgreSQL init ConfigMap..."
    kubectl apply -f "$K3S_DIR/base/configmaps/postgres-init.yaml"
    
    print_warning "PostgreSQL restart requires manual intervention"
    print_info "To apply changes, run:"
    echo "  kubectl delete pod -l app=postgres -n $NAMESPACE"
    echo "  (PostgreSQL will automatically restart with new configuration)"
}

# Function to update secrets
update_secrets() {
    print_header "Updating Secrets"
    
    print_info "Applying secrets..."
    kubectl apply -f "$K3S_DIR/base/secrets/secrets.yaml"
    
    print_warning "Services using secrets need to be restarted manually"
    print_info "To restart services, run:"
    echo "  kubectl rollout restart deployment/<deployment-name> -n $NAMESPACE"
}

# Function to restart application services
restart_apps() {
    print_header "Restarting Application Services"
    
    local apps=("point-web" "point-backoffice" "point-integration-service")
    
    for app in "${apps[@]}"; do
        if kubectl get deployment "$app" -n "$NAMESPACE" &> /dev/null; then
            print_info "Restarting $app..."
            kubectl rollout restart deployment/"$app" -n "$NAMESPACE"
        else
            print_warning "Deployment $app not found, skipping"
        fi
    done
    
    print_info "Waiting for applications to be ready..."
    for app in "${apps[@]}"; do
        if kubectl get deployment "$app" -n "$NAMESPACE" &> /dev/null; then
            kubectl rollout status deployment/"$app" -n "$NAMESPACE" --timeout=120s || print_warning "$app rollout timeout"
        fi
    done
    
    print_success "Application services restarted"
}

# Function to restart monitoring services
restart_monitoring() {
    print_header "Restarting Monitoring Services"
    
    local services=("grafana" "prometheus" "loki" "promtail")
    
    for service in "${services[@]}"; do
        if kubectl get deployment "$service" -n "$NAMESPACE" &> /dev/null; then
            print_info "Restarting $service..."
            kubectl rollout restart deployment/"$service" -n "$NAMESPACE"
        else
            print_warning "Deployment $service not found, skipping"
        fi
    done
    
    print_success "Monitoring services restarted"
}

# Function to update all and restart all
update_all() {
    print_header "Updating All Configurations"
    
    update_nginx
    update_postgres
    update_secrets
    restart_apps
    restart_monitoring
    
    print_header "Summary"
    kubectl get pods -n "$NAMESPACE"
}

# Show help
show_help() {
    cat << EOF
Update Configurations and Restart Services

Usage: $0 [options]

Options:
  --all              Update all configurations and restart all services
  --nginx            Update Nginx configuration and restart
  --postgres         Update PostgreSQL init scripts
  --secrets          Update secrets
  --apps             Restart application services only
  --monitoring       Restart monitoring services only
  --help             Show this help message

Examples:
  $0 --nginx                    # Update and restart Nginx only
  $0 --apps                     # Restart all application services
  $0 --nginx --apps             # Update Nginx and restart apps
  $0 --all                      # Update everything

EOF
}

# Parse command line arguments
if [ $# -eq 0 ]; then
    print_error "No options specified"
    show_help
    exit 1
fi

while [ $# -gt 0 ]; do
    case "$1" in
        --all)
            update_all
            exit 0
            ;;
        --nginx)
            update_nginx
            ;;
        --postgres)
            update_postgres
            ;;
        --secrets)
            update_secrets
            ;;
        --apps)
            restart_apps
            ;;
        --monitoring)
            restart_monitoring
            ;;
        --help|-h)
            show_help
            exit 0
            ;;
        *)
            print_error "Unknown option: $1"
            show_help
            exit 1
            ;;
    esac
    shift
done

print_success "Configuration update complete!"

