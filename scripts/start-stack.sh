#!/bin/bash

# Robust stack startup script with error handling and Docker environment detection
set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}🚀 Starting AI Infrastructure Stack${NC}"
echo "================================================="

# Check if .env file exists
if [ ! -f .env ]; then
    echo -e "${RED}❌ .env file not found!${NC}"
    echo -e "${YELLOW}💡 Run './scripts/generate-env.sh' first to create environment variables${NC}"
    exit 1
fi

echo -e "${GREEN}✅ Environment file found${NC}"

# Check Docker availability
if ! command -v docker &> /dev/null; then
    echo -e "${RED}❌ Docker not found!${NC}"
    exit 1
fi

# Check Docker daemon
if ! docker info &> /dev/null; then
    echo -e "${RED}❌ Docker daemon not running!${NC}"
    exit 1
fi

# Clear problematic Docker environment variables that interfere with Docker Compose
unset DOCKER_SOCKET_LOCATION
unset DOCKER_HOST
unset DOCKER_TLS_VERIFY
unset DOCKER_CERT_PATH

echo -e "${GREEN}✅ Docker environment ready${NC}"

# Function to start services with retry logic
start_services() {
    local compose_files="$1"
    local max_retries=3
    local retry=0
    
    while [ $retry -lt $max_retries ]; do
        echo -e "${BLUE}🔄 Attempt $((retry + 1))/$max_retries: Starting services...${NC}"
        
        # Use only docker compose (newer version) to avoid environment issues
        if docker compose $compose_files up -d --remove-orphans 2>&1; then
            echo -e "${GREEN}✅ Services started successfully${NC}"
            return 0
        else
            echo -e "${YELLOW}⚠️ Docker compose failed, checking for rate limiting...${NC}"
            # Check if it's a rate limiting issue
            if docker compose $compose_files pull 2>&1 | grep -q "toomanyrequests\|rate limit"; then
                echo -e "${YELLOW}💡 Docker Hub rate limit detected${NC}"
                return 2  # Special return code for rate limiting
            fi
        fi
        
        retry=$((retry + 1))
        if [ $retry -lt $max_retries ]; then
            echo -e "${YELLOW}⚠️ Attempt failed, retrying in 10 seconds...${NC}"
            sleep 10
        fi
    done
    
    echo -e "${RED}❌ Failed to start services after $max_retries attempts${NC}"
    return 1
}

# Function to check service health
check_services() {
    echo -e "${BLUE}🔍 Checking service health...${NC}"
    
    # Wait for PostgreSQL to be healthy
    local max_wait=60
    local wait_time=0
    
    while [ $wait_time -lt $max_wait ]; do
        if docker ps --filter "name=postgres" --filter "health=healthy" --format "table {{.Names}}" | grep -q postgres; then
            echo -e "${GREEN}✅ PostgreSQL is healthy${NC}"
            break
        fi
        
        echo -e "${YELLOW}⏳ Waiting for PostgreSQL to be ready... ($wait_time/$max_wait)${NC}"
        sleep 5
        wait_time=$((wait_time + 5))
    done
    
    if [ $wait_time -ge $max_wait ]; then
        echo -e "${RED}❌ PostgreSQL failed to become healthy within $max_wait seconds${NC}"
        return 1
    fi
}

# Start Supabase stack first (core infrastructure)
echo -e "${BLUE}📦 Starting Supabase stack...${NC}"
if start_services "-f docker-compose.supabase.yml"; then
    check_services
    
    # Start main application stack
    echo -e "${BLUE}📦 Starting main application stack...${NC}"
    if start_services "-f docker-compose.yml -f docker-compose.supabase.yml"; then
        echo -e "${GREEN}🎉 Stack started successfully!${NC}"
        
        # Display running services
        echo -e "${BLUE}📋 Running services:${NC}"
        docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}" | head -20
        
        # Display access URLs
        echo -e "${BLUE}🌐 Access URLs:${NC}"
        echo "  • Main Dashboard: https://app.luteceia.com"
        echo "  • Supabase Studio: https://supabase.luteceia.com"
        echo "  • N8N Automation: https://n8n.luteceia.com"
        echo "  • Flowise AI: https://flowise.luteceia.com"
        echo "  • Open WebUI: https://openwebui.luteceia.com"
        
    else
        echo -e "${RED}❌ Failed to start main application stack${NC}"
        exit 1
    fi
else
    echo -e "${RED}❌ Failed to start Supabase stack${NC}"
    
    # Check for rate limiting
    if docker compose -f docker-compose.supabase.yml pull 2>&1 | grep -q "toomanyrequests\|rate limit"; then
        echo -e "${YELLOW}💡 Docker Hub rate limit detected. Try again later or use cached images.${NC}"
    fi
    
    exit 1
fi

echo -e "${GREEN}✅ Stack startup completed successfully!${NC}"
