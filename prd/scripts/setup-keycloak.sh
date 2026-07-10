#!/bin/bash

# All-in-one Keycloak setup script
# This script performs complete Keycloak setup for development with separate realms

# Note: We don't use 'set -e' here because we want to continue even if some operations fail
# and provide better error messages

# Configuration
KEYCLOAK_URL="${KEYCLOAK_URL:-http://keycloak:8080/auth}"  # Internal cluster URL
KEYCLOAK_ADMIN="${KEYCLOAK_ADMIN:-admin}"
KEYCLOAK_ADMIN_PASSWORD="${KEYCLOAK_ADMIN_PASSWORD:-admin}"
NAMESPACE="${NAMESPACE:-point}"

# Helper function to execute curl commands inside the cluster
exec_in_cluster() {
    # Use kubectl run with a curl image to execute commands inside the cluster
    # This creates a temporary pod that gets deleted after execution
    kubectl run curl-temp-$RANDOM \
        --image=curlimages/curl:latest \
        --rm -i --restart=Never \
        --namespace="$NAMESPACE" \
        -- "$@" 2>/dev/null
}

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# Function to print colored messages
print_info() {
    echo -e "${BLUE}ℹ ${1}${NC}"
}

print_success() {
    echo -e "${GREEN}✓ ${1}${NC}"
}

print_warning() {
    echo -e "${YELLOW}⚠ ${1}${NC}"
}

print_error() {
    echo -e "${RED}✗ ${1}${NC}"
}

print_step() {
    echo -e "${CYAN}${1}${NC}"
}

echo ""
echo "╔════════════════════════════════════════════════════════════╗"
echo "║         PoInT Keycloak Complete Setup Script              ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""
echo "This script will:"
echo "  1. Create Keycloak database"
echo "  2. Start Keycloak service"
echo "  3. Configure HTTP access"
echo "  4. Create separate realms (point-frontend & point-backoffice)"
echo "  5. Configure clients, roles, and users"
echo ""
echo "Keycloak URL: $KEYCLOAK_URL"
echo "Namespace: $NAMESPACE"
echo ""

# Check if kubectl is available
if ! command -v kubectl &> /dev/null; then
    print_error "kubectl is not installed. Please install it first."
    exit 1
fi

print_success "kubectl is available"

# Check if the namespace exists
if ! kubectl get namespace "$NAMESPACE" > /dev/null 2>&1; then
    print_error "Namespace '$NAMESPACE' does not exist"
    exit 1
fi

print_success "Namespace '$NAMESPACE' exists"

# Check if jq is installed
if ! command -v jq &> /dev/null; then
    print_error "jq is not installed. Please install it first:"
    echo "  macOS: brew install jq"
    echo "  Ubuntu/Debian: sudo apt-get install jq"
    exit 1
fi

print_success "jq is installed"
echo ""

# Step 1: Create Keycloak database
print_step "📦 Step 1/5: Creating Keycloak database..."
POSTGRES_POD=$(kubectl get pods -n "$NAMESPACE" -l app=postgres -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)
if [ -z "$POSTGRES_POD" ]; then
    print_warning "PostgreSQL pod not found, skipping database creation"
else
    if kubectl exec -n "$NAMESPACE" "$POSTGRES_POD" -- psql -U postgres -lqt | cut -d \| -f 1 | grep -qw keycloak; then
        print_info "Database 'keycloak' already exists"
    else
        kubectl exec -n "$NAMESPACE" "$POSTGRES_POD" -- psql -U postgres -c "CREATE DATABASE keycloak;" > /dev/null
        print_success "Database 'keycloak' created"
    fi
fi
echo ""

# Step 3: Configure HTTP access
print_step "🔧 Step 3/5: Configuring HTTP access..."
KEYCLOAK_POD=$(kubectl get pods -n "$NAMESPACE" -l app=keycloak -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)
if [ -z "$KEYCLOAK_POD" ]; then
    print_error "Keycloak pod not found"
    exit 1
fi

kubectl exec -n "$NAMESPACE" "$KEYCLOAK_POD" -- /opt/keycloak/bin/kcadm.sh config credentials \
    --server http://localhost:8080/auth \
    --realm master \
    --user "$KEYCLOAK_ADMIN" \
    --password "$KEYCLOAK_ADMIN_PASSWORD" > /dev/null 2>&1

kubectl exec -n "$NAMESPACE" "$KEYCLOAK_POD" -- /opt/keycloak/bin/kcadm.sh update realms/master \
    -s sslRequired=NONE > /dev/null 2>&1

print_success "HTTP access configured"
echo ""

# Get admin access token
print_step "🔑 Getting admin access token..."
TOKEN=$(exec_in_cluster curl -sk -X POST "${KEYCLOAK_URL}/realms/master/protocol/openid-connect/token" \
    -H "Content-Type: application/x-www-form-urlencoded" \
    --data-urlencode "username=${KEYCLOAK_ADMIN}" \
    --data-urlencode "password=${KEYCLOAK_ADMIN_PASSWORD}" \
    --data-urlencode "grant_type=password" \
    --data-urlencode "client_id=admin-cli" | jq -r '.access_token')

if [ "$TOKEN" == "null" ] || [ -z "$TOKEN" ]; then
    print_error "Failed to get admin token. Check your credentials."
    exit 1
fi
print_success "Admin token obtained"
echo ""

# Helper functions
delete_realm_if_exists() {
    local realm_name=$1
    print_info "Checking if realm '${realm_name}' exists..."

    local status_code=$(exec_in_cluster curl -sk -o /dev/null -w "%{http_code}" \
        -X GET "${KEYCLOAK_URL}/admin/realms/${realm_name}" \
        -H "Authorization: Bearer ${TOKEN}")

    if [ "$status_code" == "200" ]; then
        print_warning "Realm '${realm_name}' exists. Deleting..."
        exec_in_cluster curl -sk -X DELETE "${KEYCLOAK_URL}/admin/realms/${realm_name}" \
            -H "Authorization: Bearer ${TOKEN}"
        print_success "Realm '${realm_name}' deleted"
        sleep 2
    else
        print_info "Realm '${realm_name}' does not exist"
    fi
}

create_realm() {
    local realm_name=$1
    local display_name=$2
    local user_registration=$3
    local verify_email=$4

    print_info "Creating realm '${realm_name}'..."

    exec_in_cluster curl -sk -X POST "${KEYCLOAK_URL}/admin/realms" \
        -H "Authorization: Bearer ${TOKEN}" \
        -H "Content-Type: application/json" \
        -d "{
            \"realm\": \"${realm_name}\",
            \"displayName\": \"${display_name}\",
            \"enabled\": true,
            \"sslRequired\": \"none\",
            \"registrationAllowed\": ${user_registration},
            \"registrationEmailAsUsername\": false,
            \"rememberMe\": true,
            \"verifyEmail\": ${verify_email},
            \"loginWithEmailAllowed\": true,
            \"duplicateEmailsAllowed\": false,
            \"resetPasswordAllowed\": true,
            \"editUsernameAllowed\": false,
            \"bruteForceProtected\": true,
            \"permanentLockout\": false,
            \"maxFailureWaitSeconds\": 900,
            \"minimumQuickLoginWaitSeconds\": 60,
            \"waitIncrementSeconds\": 60,
            \"quickLoginCheckMilliSeconds\": 1000,
            \"maxDeltaTimeSeconds\": 43200,
            \"failureFactor\": 5,
            \"defaultSignatureAlgorithm\": \"RS256\",
            \"accessTokenLifespan\": 300,
            \"ssoSessionIdleTimeout\": 1800,
            \"ssoSessionMaxLifespan\": 36000
        }"

    print_success "Realm '${realm_name}' created"
}

create_role() {
    local realm_name=$1
    local role_name=$2
    local role_description=$3

    print_info "Creating role '${role_name}' in realm '${realm_name}'..."

    exec_in_cluster curl -sk -X POST "${KEYCLOAK_URL}/admin/realms/${realm_name}/roles" \
        -H "Authorization: Bearer ${TOKEN}" \
        -H "Content-Type: application/json" \
        -d "{
            \"name\": \"${role_name}\",
            \"description\": \"${role_description}\"
        }"

    print_success "Role '${role_name}' created"
}

create_client() {
    local realm_name=$1
    local client_id=$2
    local client_name=$3
    local redirect_uris=$4
    local web_origins=$5
    local public_client=$6

    print_info "Creating client '${client_id}' in realm '${realm_name}'..."

    local client_json="{
        \"clientId\": \"${client_id}\",
        \"name\": \"${client_name}\",
        \"enabled\": true,
        \"publicClient\": ${public_client},
        \"redirectUris\": ${redirect_uris},
        \"webOrigins\": ${web_origins},
        \"standardFlowEnabled\": true,
        \"implicitFlowEnabled\": false,
        \"directAccessGrantsEnabled\": true,
        \"serviceAccountsEnabled\": false,
        \"protocol\": \"openid-connect\",
        \"attributes\": {
            \"pkce.code.challenge.method\": \"S256\"
        }
    }"

    exec_in_cluster curl -sk -X POST "${KEYCLOAK_URL}/admin/realms/${realm_name}/clients" \
        -H "Authorization: Bearer ${TOKEN}" \
        -H "Content-Type: application/json" \
        -d "${client_json}"

    print_success "Client '${client_id}' created"
}

create_user() {
    local realm_name=$1
    local username=$2
    local email=$3
    local first_name=$4
    local last_name=$5
    local password=$6

    print_info "Creating user '${username}' in realm '${realm_name}'..."

    # Create user
    local create_response=$(exec_in_cluster curl -sk -X POST "${KEYCLOAK_URL}/admin/realms/${realm_name}/users" \
        -H "Authorization: Bearer ${TOKEN}" \
        -H "Content-Type: application/json" \
        -w "\n%{http_code}" \
        -d "{
            \"username\": \"${username}\",
            \"email\": \"${email}\",
            \"firstName\": \"${first_name}\",
            \"lastName\": \"${last_name}\",
            \"enabled\": true,
            \"emailVerified\": true
        }")

    local http_code=$(echo "$create_response" | tail -n1)

    if [ "$http_code" != "201" ] && [ "$http_code" != "204" ]; then
        print_error "Failed to create user '${username}' (HTTP ${http_code})"
        return 1
    fi

    # Wait a moment for user to be created
    sleep 1

    # Get user ID
    local user_id=$(exec_in_cluster curl -sk -X GET "${KEYCLOAK_URL}/admin/realms/${realm_name}/users?username=${username}" \
        -H "Authorization: Bearer ${TOKEN}" | jq -r '.[0].id')

    if [ "$user_id" == "null" ] || [ -z "$user_id" ]; then
        print_error "Failed to get user ID for '${username}'"
        return 1
    fi

    # Set password — use jq to safely escape special characters in the password
    local password_json
    password_json=$(jq -n --arg pwd "$password" '{"type":"password","value":$pwd,"temporary":false}')

    exec_in_cluster curl -sk -X PUT "${KEYCLOAK_URL}/admin/realms/${realm_name}/users/${user_id}/reset-password" \
        -H "Authorization: Bearer ${TOKEN}" \
        -H "Content-Type: application/json" \
        -d "$password_json"

    print_success "User '${username}' created with password"
    echo "$user_id"
}

assign_role_to_user() {
    local realm_name=$1
    local user_id=$2
    local role_name=$3

    if [ -z "$user_id" ] || [ "$user_id" == "null" ]; then
        print_error "Invalid user_id for role assignment"
        return 1
    fi

    print_info "Assigning role '${role_name}' to user in realm '${realm_name}'..."

    # Get role - extract only id and name which are required for role assignment
    local role_response=$(exec_in_cluster curl -sk -X GET "${KEYCLOAK_URL}/admin/realms/${realm_name}/roles/${role_name}" \
        -H "Authorization: Bearer ${TOKEN}")

    if [ -z "$role_response" ] || [ "$role_response" == "null" ]; then
        print_error "Failed to get role '${role_name}'"
        return 1
    fi

    # Extract role id and name using jq
    local role_id=$(echo "$role_response" | jq -r '.id')
    local role_name_from_response=$(echo "$role_response" | jq -r '.name')

    if [ -z "$role_id" ] || [ "$role_id" == "null" ]; then
        print_error "Failed to extract role ID for '${role_name}'"
        return 1
    fi

    # Build the role assignment payload with only required fields
    local role_payload="[{\"id\":\"${role_id}\",\"name\":\"${role_name_from_response}\"}]"

    # Assign role to user - write response to temp file to capture both body and status
    local temp_file=$(mktemp)
    local http_code=$(exec_in_cluster curl -sk -w "%{http_code}" -o "$temp_file" -X POST "${KEYCLOAK_URL}/admin/realms/${realm_name}/users/${user_id}/role-mappings/realm" \
        -H "Authorization: Bearer ${TOKEN}" \
        -H "Content-Type: application/json" \
        -d "$role_payload")

    if [ "$http_code" == "204" ] || [ "$http_code" == "200" ]; then
        print_success "Role '${role_name}' assigned to user"
    else
        print_warning "Role assignment returned HTTP ${http_code}"
        if [ -s "$temp_file" ]; then
            print_warning "Response: $(cat "$temp_file")"
        fi
    fi

    rm -f "$temp_file"
}

# Step 4: Create Frontend Realm
print_step "📱 Step 4/5: Creating Frontend Realm (point-frontend)..."
echo ""

delete_realm_if_exists "point-frontend"

create_realm "point-frontend" "PoInT Portal" true true

echo ""
print_info "Creating roles in point-frontend..."
create_role "point-frontend" "USER" "Default user role for frontend users"

echo ""
print_info "Creating clients in point-frontend..."
create_client "point-frontend" "point-web" "PoInT Web Application" \
    "[\"https://point.dgterritorio.gov.pt/*\", \"https://point.dgterritorio.gov.pt\"]" \
    "[\"https://point.dgterritorio.gov.pt\"]" \
    true

echo ""
print_info "Creating frontend user..."
user_id=$(create_user "point-frontend" "user" "user@point.gov.pt" "Frontend" "User" "user123")
if [ -n "$user_id" ] && [ "$user_id" != "null" ]; then
    assign_role_to_user "point-frontend" "$user_id" "USER" || print_warning "Failed to assign role to user"
else
    print_warning "User creation may have failed, but continuing..."
fi

echo ""
print_success "Frontend realm setup complete!"
echo ""

# Step 5: Create Backoffice Realm
print_step "🏢 Step 5/5: Creating Backoffice Realm (point-backoffice)..."
echo ""

delete_realm_if_exists "point-backoffice"

create_realm "point-backoffice" "PoInT Backoffice" false false

echo ""
print_info "Creating roles in point-backoffice..."
create_role "point-backoffice" "ADMIN" "Administrator with full access"
create_role "point-backoffice" "EDITOR" "Editor with content management access"
create_role "point-backoffice" "VIEWER" "Viewer with read-only access"

echo ""
print_info "Creating clients in point-backoffice..."
create_client "point-backoffice" "point-backoffice" "PoInT Backoffice Application" \
    "[\"https://point.dgterritorio.gov.pt/backoffice/*\", \"https://point.dgterritorio.gov.pt/backoffice\"]" \
    "[\"https://point.dgterritorio.gov.pt/backoffice\"]" \
    true

echo ""
print_info "Creating backoffice users..."

# Create admin user
admin_id=$(create_user "point-backoffice" "admin" "admin@point.gov.pt" "System" "Administrator" "admin123")
if [ -n "$admin_id" ] && [ "$admin_id" != "null" ]; then
    assign_role_to_user "point-backoffice" "$admin_id" "ADMIN" || print_warning "Failed to assign ADMIN role"
else
    print_warning "Admin user creation may have failed"
fi

# Create manager user
manager_id=$(create_user "point-backoffice" "manager" "manager@point.gov.pt" "Content" "Manager" "manager123")
if [ -n "$manager_id" ] && [ "$manager_id" != "null" ]; then
    assign_role_to_user "point-backoffice" "$manager_id" "EDITOR" || print_warning "Failed to assign EDITOR role"
else
    print_warning "Manager user creation may have failed"
fi

echo ""
print_success "Backoffice realm setup complete!"
echo ""

# Success!
echo ""
echo "╔════════════════════════════════════════════════════════════╗"
echo "║              ✨ Keycloak Setup Complete! ✨                ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""
echo "┌────────────────────────────────────────────────────────────┐"
echo "│                  KEYCLOAK ADMIN CONSOLE                    │"
echo "├────────────────────────────────────────────────────────────┤"
echo "│ URL:      $KEYCLOAK_URL/admin                              │"
echo "│ Username: $KEYCLOAK_ADMIN                                  │"
echo "│ Password: $KEYCLOAK_ADMIN_PASSWORD                         │"
echo "└────────────────────────────────────────────────────────────┘"
echo ""
echo "┌────────────────────────────────────────────────────────────┐"
echo "│ FRONTEND REALM: point-frontend                             │"
echo "├────────────────────────────────────────────────────────────┤"
echo "│ Client ID:      point-web                                  │"
echo "│ Client Type:    Public (PKCE enabled)                      │"
echo "│ Redirect URI:   https://point.dgterritorio.gov.pt/*                    │"
echo "│ User Registration: Enabled                                 │"
echo "│ Email Verification: Enabled                                │"
echo "├────────────────────────────────────────────────────────────┤"
echo "│ USERS:                                                     │"
echo "│   Username: user                                           │"
echo "│   Password: user123                                        │"
echo "│   Email:    user@point.gov.pt                              │"
echo "│   Role:     USER                                           │"
echo "└────────────────────────────────────────────────────────────┘"
echo ""
echo "┌────────────────────────────────────────────────────────────┐"
echo "│ BACKOFFICE REALM: point-backoffice                         │"
echo "├────────────────────────────────────────────────────────────┤"
echo "│ Client ID:      point-backoffice                           │"
echo "│ Client Type:    Confidential                               │"
echo "│ Redirect URI:   https://point.dgterritorio.gov.pt/backoffice/*             │"
echo "│ User Registration: Disabled                                │"
echo "│ Email Verification: Disabled                               │"
echo "├────────────────────────────────────────────────────────────┤"
echo "│ USERS:                                                     │"
echo "│   1. Username: admin                                       │"
echo "│      Password: admin123                                    │"
echo "│      Email:    admin@point.gov.pt                          │"
echo "│      Role:     ADMIN                                       │"
echo "│                                                            │"
echo "│   2. Username: manager                                     │"
echo "│      Password: manager123                                  │"
echo "│      Email:    manager@point.gov.pt                        │"
echo "│      Role:     EDITOR                                      │"
echo "└────────────────────────────────────────────────────────────┘"
echo ""
echo "╔════════════════════════════════════════════════════════════╗"
echo "║                       NEXT STEPS                           ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""
print_info "1. Update point-web/.env.local:"
echo "   NEXT_PUBLIC_KEYCLOAK_URL=$KEYCLOAK_URL"
echo "   NEXT_PUBLIC_KEYCLOAK_REALM=point-frontend"
echo "   NEXT_PUBLIC_KEYCLOAK_CLIENT_ID=point-web"
echo "   NEXT_PUBLIC_API_BASE_URL=https://point.dgterritorio.gov.pt/api"
echo ""
print_info "2. Update point-backoffice/.env.local:"
echo "   NEXT_PUBLIC_KEYCLOAK_URL=$KEYCLOAK_URL"
echo "   NEXT_PUBLIC_KEYCLOAK_REALM=point-backoffice"
echo "   NEXT_PUBLIC_KEYCLOAK_CLIENT_ID=point-backoffice"
echo "   NEXT_PUBLIC_API_BASE_URL=https://point.dgterritorio.gov.pt/api"
echo ""
print_info "3. Update point-integration-service application.properties:"
echo "   See KEYCLOAK_REALM_SEPARATION.md for backend configuration"
echo ""
print_info "4. Start the applications:"
echo "   Backend:    cd point-integration-service && mvn spring-boot:run"
echo "   Frontend:   cd point-web && npm run dev"
echo "   Backoffice: cd point-backoffice && npm run dev"
echo ""
print_info "5. Test the applications:"
echo "   Frontend:   https://point.dgterritorio.gov.pt (login as 'user')"
echo "   Backoffice: https://point.dgterritorio.gov.pt/backoffice (login as 'admin' or 'manager')"
echo ""
echo "╔════════════════════════════════════════════════════════════╗"
echo "║                      DOCUMENTATION                         ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""
echo "  📖 Quick Start:        QUICK_START_SEPARATE_REALMS.md"
echo "  📖 Realm Separation:   KEYCLOAK_REALM_SEPARATION.md"
echo "  📖 Setup Guide:        KEYCLOAK_SETUP.md"
echo "  📖 Scripts:            scripts/README.md"
echo ""
print_success "Setup complete! 🎉"
echo ""

