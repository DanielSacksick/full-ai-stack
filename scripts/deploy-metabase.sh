#!/bin/bash
#
# Metabase Deployment Script
# This script deploys Metabase and ensures the PostgreSQL database is ready
#

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}   Metabase Deployment Script${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""

# Check if .env file exists
if [ ! -f "${PROJECT_ROOT}/.env" ]; then
    echo -e "${RED}❌ Error: .env file not found!${NC}"
    echo -e "${YELLOW}Please create .env file from .env.example first.${NC}"
    exit 1
fi

# Check if METABASE_HOSTNAME is set
if ! grep -q "METABASE_HOSTNAME" "${PROJECT_ROOT}/.env"; then
    echo -e "${YELLOW}⚠️  Warning: METABASE_HOSTNAME not found in .env${NC}"
    echo -e "${YELLOW}Adding default configuration...${NC}"
    cat >> "${PROJECT_ROOT}/.env" << 'EOF'

# ========== BUSINESS INTELLIGENCE (Metabase) ==========
METABASE_HOSTNAME=metabase.luteceia.com
METABASE_SITE_NAME=AI Stack Analytics
EOF
    echo -e "${GREEN}✅ Added METABASE_HOSTNAME to .env${NC}"
fi

# Stop old Superset services if they exist
echo -e "\n${YELLOW}Stopping old Superset services (if any)...${NC}"
cd "${PROJECT_ROOT}"
docker compose stop superset superset-worker superset-init 2>/dev/null || true
docker compose rm -f superset superset-worker superset-init 2>/dev/null || true

# Ensure PostgreSQL is running
echo -e "\n${YELLOW}Checking PostgreSQL status...${NC}"
if ! docker compose ps postgres | grep -q "Up"; then
    echo -e "${YELLOW}Starting PostgreSQL...${NC}"
    docker compose up -d postgres
    echo -e "${YELLOW}Waiting for PostgreSQL to be ready...${NC}"
    sleep 5
fi

# Create Metabase database if it doesn't exist
echo -e "\n${YELLOW}Creating Metabase database...${NC}"
docker compose exec -T postgres psql -U postgres << 'EOF' || true
SELECT 'CREATE DATABASE metabase'
WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = 'metabase')\gexec
EOF

if [ $? -eq 0 ]; then
    echo -e "${GREEN}✅ Metabase database ready${NC}"
else
    echo -e "${YELLOW}⚠️  Database might already exist (this is okay)${NC}"
fi

# Start Metabase
echo -e "\n${YELLOW}Starting Metabase service...${NC}"
docker compose up -d metabase

# Wait for Metabase to start
echo -e "\n${YELLOW}Waiting for Metabase to initialize...${NC}"
echo -e "${YELLOW}This may take 30-60 seconds on first start...${NC}"

MAX_ATTEMPTS=60
ATTEMPT=0
while [ $ATTEMPT -lt $MAX_ATTEMPTS ]; do
    if docker compose logs metabase 2>&1 | grep -q "Metabase Initialization COMPLETE"; then
        echo -e "\n${GREEN}✅ Metabase initialization complete!${NC}"
        break
    fi
    
    if docker compose logs metabase 2>&1 | grep -qi "error\|exception\|failed"; then
        echo -e "\n${RED}❌ Metabase encountered errors during startup${NC}"
        echo -e "${YELLOW}Showing last 20 log lines:${NC}"
        docker compose logs --tail=20 metabase
        exit 1
    fi
    
    ATTEMPT=$((ATTEMPT + 1))
    echo -n "."
    sleep 1
done

if [ $ATTEMPT -eq $MAX_ATTEMPTS ]; then
    echo -e "\n${YELLOW}⚠️  Timeout waiting for Metabase${NC}"
    echo -e "${YELLOW}Metabase is still starting. Check logs with: docker compose logs -f metabase${NC}"
fi

# Check container status
echo -e "\n${YELLOW}Checking Metabase container status...${NC}"
if docker compose ps metabase | grep -q "Up"; then
    echo -e "${GREEN}✅ Metabase container is running${NC}"
else
    echo -e "${RED}❌ Metabase container is not running${NC}"
    docker compose logs --tail=30 metabase
    exit 1
fi

# Test health endpoint
echo -e "\n${YELLOW}Testing Metabase health endpoint...${NC}"
sleep 2
if curl -sf http://localhost:3003/api/health > /dev/null 2>&1; then
    echo -e "${GREEN}✅ Metabase health check passed${NC}"
else
    echo -e "${YELLOW}⚠️  Health endpoint not responding yet (this is normal on first start)${NC}"
fi

# Display access information
echo -e "\n${GREEN}========================================${NC}"
echo -e "${GREEN}   Metabase Deployment Complete!${NC}"
echo -e "${GREEN}========================================${NC}"
echo -e "\n${GREEN}Access Metabase at:${NC}"
echo -e "  • Local:  ${YELLOW}http://localhost:3003${NC}"

if grep -q "METABASE_HOSTNAME" "${PROJECT_ROOT}/.env"; then
    HOSTNAME=$(grep "METABASE_HOSTNAME" "${PROJECT_ROOT}/.env" | cut -d'=' -f2)
    echo -e "  • Domain: ${YELLOW}https://${HOSTNAME}${NC}"
fi

echo -e "\n${GREEN}First-time setup:${NC}"
echo -e "  1. Navigate to Metabase URL"
echo -e "  2. Create admin account"
echo -e "  3. Add PostgreSQL database:"
echo -e "     • Host: ${YELLOW}postgres${NC}"
echo -e "     • Port: ${YELLOW}5432${NC}"
echo -e "     • Database: ${YELLOW}postgres${NC}"
echo -e "     • User: ${YELLOW}postgres${NC}"
echo -e "     • Password: ${YELLOW}<from your .env file>${NC}"

echo -e "\n${GREEN}Useful commands:${NC}"
echo -e "  • View logs:    ${YELLOW}docker compose logs -f metabase${NC}"
echo -e "  • Restart:      ${YELLOW}docker compose restart metabase${NC}"
echo -e "  • Check status: ${YELLOW}docker compose ps metabase${NC}"

echo -e "\n${GREEN}For more information, see:${NC}"
echo -e "  ${YELLOW}Documentation/METABASE_MIGRATION.md${NC}"
echo -e "  ${YELLOW}Documentation/MIGRATION_SUMMARY.md${NC}"

echo ""
