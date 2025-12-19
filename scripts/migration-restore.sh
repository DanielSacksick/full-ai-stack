#!/bin/bash

# AI Stack Migration Restore Script
# Restores complete backup on new server

set -euo pipefail

BACKUP_DIR="$HOME/migration-backup"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
LOG_FILE="./migration_restore_$TIMESTAMP.log"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

log() {
    echo -e "${BLUE}[$(date +'%Y-%m-%d %H:%M:%S')]${NC} $1" | tee -a "$LOG_FILE"
}

error() {
    echo -e "${RED}[ERROR]${NC} $1" | tee -a "$LOG_FILE"
    exit 1
}

success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1" | tee -a "$LOG_FILE"
}

warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1" | tee -a "$LOG_FILE"
}

# Check prerequisites
check_prerequisites() {
    log "Checking prerequisites..."
    
    # Check if Docker is installed
    if ! command -v docker &> /dev/null; then
        error "Docker is not installed. Please install Docker first."
    fi
    
    # Check if Docker Compose is installed
    if ! command -v docker-compose &> /dev/null && ! docker compose version &> /dev/null; then
        error "Docker Compose is not installed. Please install Docker Compose first."
    fi
    
    # Check if backup directory exists
    if [ ! -d "$BACKUP_DIR" ]; then
        error "Backup directory not found: $BACKUP_DIR"
    fi
    
    # Check if external network exists
    if ! docker network ls | grep -q ai_services_network; then
        log "Creating external network: ai_services_network"
        docker network create ai_services_network
    fi
    
    success "Prerequisites check passed"
}

# Restore configuration files
restore_configs() {
    log "Restoring configuration files..."
    
    if [ ! -d "$BACKUP_DIR/configs" ]; then
        error "Configuration backup not found: $BACKUP_DIR/configs"
    fi
    
    # Copy configuration files
    cp -r "$BACKUP_DIR/configs/local-package-v3-clean/"* ./
    
    # Restore SSL certificates if they exist
    if [ -d "$BACKUP_DIR/configs/certificates" ]; then
        mkdir -p volumes/neo4j/
        cp -r "$BACKUP_DIR/configs/certificates" volumes/neo4j/
        log "Neo4j SSL certificates restored"
    fi
    
    success "Configuration files restored"
}

# Restore Docker volumes
restore_volumes() {
    log "Starting Docker volumes restore..."
    
    if [ ! -d "$BACKUP_DIR/volumes" ]; then
        error "Volume backups not found: $BACKUP_DIR/volumes"
    fi
    
    local volume_backups=$(ls "$BACKUP_DIR/volumes/"*.tar.gz 2>/dev/null || true)
    
    if [ -z "$volume_backups" ]; then
        warning "No volume backups found to restore"
        return
    fi
    
    local total_volumes=$(echo "$volume_backups" | wc -l)
    local current=0
    
    echo "$volume_backups" | while read -r backup_file; do
        current=$((current + 1))
        local volume_name=$(basename "$backup_file" .tar.gz)
        
        log "Restoring volume $current/$total_volumes: $volume_name"
        
        # Create volume
        docker volume create "$volume_name" > /dev/null
        
        # Restore volume data
        docker run --rm \
            -v "$volume_name:/target" \
            -v "$BACKUP_DIR/volumes:/backup:ro" \
            alpine:latest \
            tar xzf "/backup/$(basename "$backup_file")" -C /target
        
        # Verify restoration
        local volume_exists=$(docker volume ls --format "{{.Name}}" | grep "^${volume_name}$" || true)
        if [ -n "$volume_exists" ]; then
            log "✓ Volume $volume_name restored"
        else
            error "Failed to restore volume: $volume_name"
        fi
    done
    
    success "All Docker volumes restored"
}

# Restore databases
restore_databases() {
    log "Starting database restore..."
    
    if [ ! -f "$BACKUP_DIR/databases/postgres_full_dump.sql" ]; then
        error "PostgreSQL backup not found: $BACKUP_DIR/databases/postgres_full_dump.sql"
    fi
    
    # Start PostgreSQL
    log "Starting PostgreSQL..."
    docker compose -f docker-compose.supabase.yml up -d db
    
    # Wait for database to be ready
    log "Waiting for PostgreSQL to be ready..."
    local retries=60
    while [ $retries -gt 0 ]; do
        if docker exec postgres pg_isready -U postgres > /dev/null 2>&1; then
            break
        fi
        sleep 2
        retries=$((retries - 1))
    done
    
    if [ $retries -eq 0 ]; then
        error "PostgreSQL failed to start within timeout"
    fi
    
    log "PostgreSQL is ready, restoring database..."
    
    # Restore full database dump
    docker exec -i postgres psql -U postgres < "$BACKUP_DIR/databases/postgres_full_dump.sql"
    
    # Verify restoration
    local db_count=$(docker exec postgres psql -U postgres -t -c "SELECT count(*) FROM pg_database WHERE datistemplate = false;" | xargs)
    log "✓ Database restored with $db_count databases"
    
    success "Database restore completed"
}

# Update environment for new server
update_environment() {
    log "Updating environment configuration for new server..."
    
    if [ ! -f ".env" ]; then
        warning ".env file not found, skipping environment update"
        return
    fi
    
    # Backup original .env
    cp .env .env.backup
    
    # Prompt for new domain
    echo ""
    echo -e "${YELLOW}Please update the following environment variables for your new server:${NC}"
    
    # Extract current domain from .env
    local current_domain=$(grep -E "^[A-Z_]*HOSTNAME=" .env | head -1 | cut -d'=' -f2 | sed 's/.*\.\([^.]*\.[^.]*\)$/\1/' || echo "example.com")
    
    echo "Current domain appears to be: $current_domain"
    read -p "Enter new domain (or press Enter to keep current): " new_domain
    
    if [ -n "$new_domain" ] && [ "$new_domain" != "$current_domain" ]; then
        log "Updating domain from $current_domain to $new_domain"
        sed -i "s/$current_domain/$new_domain/g" .env
    fi
    
    # Update API URLs
    if grep -q "API_EXTERNAL_URL" .env; then
        local current_api_url=$(grep "API_EXTERNAL_URL" .env | cut -d'=' -f2)
        echo "Current API URL: $current_api_url"
        read -p "Enter new API URL (or press Enter to keep current): " new_api_url
        
        if [ -n "$new_api_url" ]; then
            sed -i "s|API_EXTERNAL_URL=.*|API_EXTERNAL_URL=$new_api_url|" .env
        fi
    fi
    
    success "Environment configuration updated"
}

# Start services gradually
start_services() {
    log "Starting services gradually..."
    
    # Start core infrastructure first
    log "Starting core infrastructure..."
    docker compose -f docker-compose.supabase.yml up -d db kong
    sleep 10
    
    # Start main infrastructure
    log "Starting main infrastructure..."
    docker compose up -d caddy redis valkey
    sleep 5
    
    # Start data services
    log "Starting data services..."
    docker compose up -d qdrant neo4j
    sleep 10
    
    # Start AI services
    log "Starting AI services..."
    docker compose up -d ollama-cpu open-webui
    sleep 10
    
    # Start automation services
    log "Starting automation services..."
    docker compose up -d n8n flowise
    sleep 10
    
    # Start remaining services
    log "Starting remaining services..."
    docker compose up -d
    docker compose -f docker-compose.supabase.yml up -d
    
    success "All services started"
}

# Validate restoration
validate_restoration() {
    log "Validating restoration..."
    
    # Wait for services to be fully ready
    sleep 30
    
    local validation_errors=0
    
    # Check database
    log "Validating database..."
    if docker exec postgres psql -U postgres -c "\l" > /dev/null 2>&1; then
        log "✓ PostgreSQL is accessible"
    else
        error "✗ PostgreSQL validation failed"
        validation_errors=$((validation_errors + 1))
    fi
    
    # Check Supabase services
    log "Validating Supabase services..."
    local supabase_services=("auth" "rest" "storage" "realtime")
    for service in "${supabase_services[@]}"; do
        if docker ps | grep -q "supabase.*$service"; then
            log "✓ Supabase $service is running"
        else
            warning "✗ Supabase $service is not running"
            validation_errors=$((validation_errors + 1))
        fi
    done
    
    # Check main services
    log "Validating main services..."
    local main_services=("caddy" "redis" "qdrant" "neo4j" "ollama" "open-webui" "n8n" "flowise")
    for service in "${main_services[@]}"; do
        if docker ps | grep -q "$service"; then
            log "✓ $service is running"
        else
            warning "✗ $service is not running"
            validation_errors=$((validation_errors + 1))
        fi
    done
    
    # Test HTTP endpoints
    log "Testing HTTP endpoints..."
    local endpoints=(
        "http://localhost:3000:Open WebUI"
        "http://localhost:5678:n8n"
        "http://localhost:3001:Flowise"
        "http://localhost:6333:Qdrant"
        "http://localhost:7474:Neo4j"
    )
    
    for endpoint_info in "${endpoints[@]}"; do
        local url=$(echo "$endpoint_info" | cut -d':' -f1-2)
        local name=$(echo "$endpoint_info" | cut -d':' -f3)
        
        if curl -f -s "$url" > /dev/null 2>&1; then
            log "✓ $name endpoint is accessible"
        else
            warning "✗ $name endpoint is not accessible"
            validation_errors=$((validation_errors + 1))
        fi
    done
    
    if [ $validation_errors -eq 0 ]; then
        success "All validation checks passed!"
    else
        warning "$validation_errors validation issues found. Check logs for details."
    fi
}

# Create post-migration summary
create_post_migration_summary() {
    log "Creating post-migration summary..."
    
    cat > "MIGRATION_COMPLETE.md" << EOF
# AI Stack Migration Complete

**Migration Date:** $(date)
**Target Server:** $(hostname)
**Source Backup:** $BACKUP_DIR

## Migration Status: ✅ COMPLETE

### Services Status
$(docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}")

### Next Steps

1. **Update DNS Records**
   - Point your domains to this new server
   - Update A/AAAA records for all hostnames

2. **SSL Certificates**
   - Caddy will automatically obtain new certificates
   - Verify HTTPS is working for all services

3. **Test All Functionality**
   - Login to Open WebUI: http://localhost:3000
   - Access n8n: http://localhost:5678
   - Check Flowise: http://localhost:3001
   - Verify Supabase Studio: http://localhost:3002

4. **Backup Validation**
   - Test n8n workflows
   - Verify Ollama models are available
   - Check database data integrity
   - Validate vector embeddings in Qdrant

5. **Performance Optimization**
   - Monitor resource usage
   - Adjust Docker memory limits if needed
   - Optimize database settings

## Service URLs (Update DNS)
- Open WebUI: \${WEBUI_HOSTNAME}
- n8n: \${N8N_HOSTNAME}
- Flowise: \${FLOWISE_HOSTNAME}
- Supabase: \${SUPABASE_HOSTNAME}
- Qdrant: \${QDRANT_HOSTNAME}
- Neo4j: \${NEO4J_HOSTNAME}

## Troubleshooting
If any service fails to start:
1. Check logs: \`docker logs <service-name>\`
2. Verify volumes: \`docker volume ls\`
3. Check network: \`docker network ls\`
4. Restart specific service: \`docker compose restart <service>\`

## Support Commands
\`\`\`bash
# View all logs
make logs

# Check service status
make status

# Run health checks
make test

# Restart all services
make restart
\`\`\`
EOF

    success "Post-migration summary created: MIGRATION_COMPLETE.md"
}

# Main execution
main() {
    log "Starting AI Stack Migration Restore"
    log "Backup source: $BACKUP_DIR"
    
    check_prerequisites
    restore_configs
    restore_volumes
    restore_databases
    update_environment
    start_services
    validate_restoration
    create_post_migration_summary
    
    success "Migration restore completed successfully!"
    success "Log file: $LOG_FILE"
    
    echo ""
    echo -e "${GREEN}🎉 Migration Complete!${NC}"
    echo ""
    echo -e "${YELLOW}Next steps:${NC}"
    echo "1. Update DNS records to point to this server"
    echo "2. Test all services and functionality"
    echo "3. Update SSL certificates if needed"
    echo "4. Run comprehensive tests: make test"
    echo ""
    echo -e "${BLUE}Service URLs:${NC}"
    echo "- Open WebUI: http://localhost:3000"
    echo "- n8n: http://localhost:5678"
    echo "- Flowise: http://localhost:3001"
    echo "- Supabase Studio: http://localhost:3002"
}

# Run main function
main "$@"
