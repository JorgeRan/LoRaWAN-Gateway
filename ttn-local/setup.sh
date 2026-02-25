#!/bin/bash
# TTN Stack Setup and Maintenance Script
# This script intelligently handles setup, ensuring migrations and users are created only once
# Data is persisted in Docker named volumes - gateways, applications, and users survive compose down/up

set -e

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
cd "$SCRIPT_DIR"

# Check if docker-compose is available
if ! command -v docker-compose &> /dev/null; then
    echo "❌ docker-compose not found. Please install it first."
    exit 1
fi

# Determine if we need sudo or use docker compose (v2)
if command -v docker-compose &> /dev/null; then
    DOCKER_COMPOSE="docker-compose"
    # Check if docker-compose requires sudo
    if ! docker-compose ps &> /dev/null 2>&1; then
        DOCKER_COMPOSE="sudo docker-compose"
    fi
elif command -v docker &> /dev/null; then
    DOCKER_COMPOSE="docker compose"
    # Check if docker compose requires sudo
    if ! docker compose ps &> /dev/null 2>&1; then
        DOCKER_COMPOSE="sudo docker compose"
    fi
else
    echo "❌ Neither docker-compose nor docker found. Please install Docker."
    exit 1
fi

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

print_header() {
    echo -e "${BLUE}========================================"
    echo "  $1"
    echo -e "========================================${NC}"
}

print_success() {
    echo -e "${GREEN}✅ $1${NC}"
}

print_error() {
    echo -e "${RED}❌ $1${NC}"
}

print_warning() {
    echo -e "${YELLOW}⚠️  $1${NC}"
}

print_info() {
    echo -e "${BLUE}ℹ️  $1${NC}"
}

# Check if this is a fresh setup or restart
check_if_setup_done() {
    # Check if users table has any data
    USERS_COUNT=$($DOCKER_COMPOSE exec -T postgres psql -U ttn -d ttn_lorawan -c "SELECT COUNT(*) FROM users;" 2>/dev/null | tail -1 | tr -d ' ' || echo "0")
    USERS_COUNT=${USERS_COUNT:-0}  # Default to 0 if empty
    if [ "$USERS_COUNT" -gt 0 ] 2>/dev/null; then
        return 0  # Setup already done
    else
        return 1  # Fresh setup needed
    fi
}

# Main script starts here
print_header "TTN Stack Setup and Maintenance"

# Step 1: Start containers
print_info "Starting containers..."
$DOCKER_COMPOSE up -d > /dev/null 2>&1

print_info "Waiting 15 seconds for services to initialize..."
sleep 15

# Step 2: Verify containers are running
print_info "Checking container status..."
if $DOCKER_COMPOSE ps | grep -q "Up"; then
    print_success "All containers are running"
else
    print_error "Some containers are not running"
    exit 1
fi

# Step 3: Check if setup has already been done
print_info "Checking if database is already initialized..."
if check_if_setup_done; then
    print_success "Database already initialized, skipping migrations and user creation"
    SKIP_SETUP=true
else
    print_info "Fresh database detected, running initial setup..."
    SKIP_SETUP=false
fi

# Step 4: Run database migrations (safe to run multiple times)
if [ "$SKIP_SETUP" = false ]; then
    print_info "Running database migrations..."
    
    echo "   - Identity Server..."
    $DOCKER_COMPOSE exec -T stack ttn-lw-stack is-db migrate 2>&1 | grep -E "(Applied|Unapplied|ERROR)" || echo "   ✅ IS migrations complete"
    
    echo "   - Application Server..."
    $DOCKER_COMPOSE exec -T stack ttn-lw-stack as-db migrate 2>&1 | grep -E "(Setting|Applied|ERROR)" || echo "   ✅ AS migrations complete"
    
    echo "   - Join Server..."
    $DOCKER_COMPOSE exec -T stack ttn-lw-stack js-db migrate 2>&1 | grep -E "(Setting|Applied|ERROR)" || echo "   ✅ JS migrations complete"
    
    echo "   - Network Server..."
    $DOCKER_COMPOSE exec -T stack ttn-lw-stack ns-db migrate --force 2>&1 | grep -E "(Setting|Applied|ERROR)" || echo "   ✅ NS migrations complete"
    
    # Step 5: Create admin user
    print_info "Creating admin user..."
    if $DOCKER_COMPOSE exec -T stack ttn-lw-stack is-db create-admin-user \
        --id admin --email admin@localhost.invalid --password admin123 2>&1 | grep -q "Created user"; then
        print_success "Admin user created (admin/admin123)"
    else
        print_error "Failed to create admin user"
    fi
    
    # Step 6: Create OAuth client
    print_info "Creating OAuth console client..."
    if $DOCKER_COMPOSE exec -T stack ttn-lw-stack is-db create-oauth-client \
        --id console --name Console --owner admin \
        --redirect-uri /console/oauth/callback --secret console 2>&1 | grep -q "Created OAuth client"; then
        print_success "OAuth client created"
    else
        print_error "Failed to create OAuth client"
    fi
else
    print_info "Skipping migrations and user creation (already initialized)"
fi

# Step 7: Restart stack to ensure fresh state
print_info "Restarting stack service..."
$DOCKER_COMPOSE restart stack > /dev/null 2>&1

print_info "Waiting 10 seconds for stack to stabilize..."
sleep 10

# Step 8: Verify health
print_info "Verifying system health..."
if curl -s http://localhost:1885/healthz | grep -q "OK"; then
    print_success "API health check passed"
else
    print_warning "API health check delayed - stack may still be initializing"
fi

# Step 9: Test authentication
print_info "Testing authentication..."
HTTP_CODE=$(curl -s -w "%{http_code}" -X POST http://localhost:1885/oauth/api/auth/login \
    -d "user_id=admin&password=admin123" -o /dev/null 2>/dev/null)

if [ "$HTTP_CODE" == "204" ]; then
    print_success "Authentication working (HTTP 204)"
elif [ "$HTTP_CODE" == "500" ]; then
    print_warning "Stack still initializing (got HTTP 500), waiting 10 more seconds..."
    sleep 10
    HTTP_CODE=$(curl -s -w "%{http_code}" -X POST http://localhost:1885/oauth/api/auth/login \
        -d "user_id=admin&password=admin123" -o /dev/null 2>/dev/null)
    if [ "$HTTP_CODE" == "204" ]; then
        print_success "Authentication working (HTTP 204)"
    else
        print_error "Authentication still failing after retry (HTTP $HTTP_CODE)"
    fi
else
    print_error "Unexpected HTTP response: $HTTP_CODE"
fi

# Final status
print_header "Setup Complete!"
echo ""
print_success "Container Status:"
$DOCKER_COMPOSE ps | grep -E "ttn-|Status"
echo ""
print_info "Next steps:"
echo "   1. Open http://localhost:1885/console in your browser"
echo "   2. Log in with: admin / admin123"
echo "   3. Create applications, gateways, and devices"
echo ""
print_info "Useful commands:"
echo "   View logs:        $DOCKER_COMPOSE logs -f stack"
echo "   Stop stack:       $DOCKER_COMPOSE down"
echo "   Restart stack:    $DOCKER_COMPOSE restart stack"
echo "   Database query:   $DOCKER_COMPOSE exec -T postgres psql -U ttn -d ttn_lorawan -c 'SELECT COUNT(*) FROM users;'"
echo ""
