#!/bin/bash

# AI Stack Migration Backup Script
# Creates complete backup of all services and data for migration

set -euo pipefail

BACKUP_DIR="$HOME/migration-backup"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
LOG_FILE="$BACKUP_DIR/migration_backup_$TIMESTAMP.log"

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

# Create backup directory structure
create_backup_structure() {
    log "Creating backup directory structure..."
    mkdir -p "$BACKUP_DIR"/{volumes,configs,databases,exports,scripts}
    touch "$LOG_FILE"
}

# Backup configuration files
backup_configs() {
    log "Backing up configuration files..."
    
    # Copy entire project directory
    cp -r "$(pwd)" "$BACKUP_DIR/configs/"
    
    # Backup important individual files
    cp .env "$BACKUP_DIR/configs/" 2>/dev/null || warning ".env file not found"
    cp docker-compose*.yml "$BACKUP_DIR/configs/" 2>/dev/null || warning "Docker compose files not found"
    cp Caddyfile "$BACKUP_DIR/configs/" 2>/dev/null || warning "Caddyfile not found"
    cp kong.yml "$BACKUP_DIR/configs/" 2>/dev/null || warning "kong.yml not found"
    cp Makefile "$BACKUP_DIR/configs/" 2>/dev/null || warning "Makefile not found"
    
    # Backup SSL certificates if they exist
    if [ -d "volumes/neo4j/certificates" ]; then
        cp -r volumes/neo4j/certificates "$BACKUP_DIR/configs/"
        log "Neo4j SSL certificates backed up"
    fi
    
    success "Configuration files backed up"
}

# Stop services gracefully
stop_services() {
    log "Stopping services gracefully..."
    
    # Stop main stack
    if docker compose ps -q > /dev/null 2>&1; then
        docker compose down --timeout 30
        log "Main stack stopped"
    fi
    
    # Stop Supabase stack
    if docker compose -f docker-compose.supabase.yml ps -q > /dev/null 2>&1; then
        docker compose -f docker-compose.supabase.yml down --timeout 30
        log "Supabase stack stopped"
    fi
    
    success "All services stopped"
}

# Backup Docker volumes
backup_volumes() {
    log "Starting Docker volumes backup..."
    
    # Get list of project volumes
    local volumes=$(docker volume ls --format "{{.Name}}" | grep -E "(local-package-v3-clean|local-package-v3-main)" || true)
    
    if [ -z "$volumes" ]; then
        warning "No project volumes found to backup"
        return
    fi
    
    local total_volumes=$(echo "$volumes" | wc -l)
    local current=0
    
    echo "$volumes" | while read -r volume; do
        current=$((current + 1))
        log "Backing up volume $current/$total_volumes: $volume"
        
        # Create compressed backup of volume
        docker run --rm \
            -v "$volume:/source:ro" \
            -v "$BACKUP_DIR/volumes:/backup" \
            alpine:latest \
            tar czf "/backup/${volume}.tar.gz" -C /source .
        
        # Verify backup was created
        if [ -f "$BACKUP_DIR/volumes/${volume}.tar.gz" ]; then
            local size=$(du -h "$BACKUP_DIR/volumes/${volume}.tar.gz" | cut -f1)
            log "✓ Volume $volume backed up ($size)"
        else
            error "Failed to backup volume: $volume"
        fi
    done
    
    success "All Docker volumes backed up"
}

# Backup databases
backup_databases() {
    log "Starting database backups..."
    
    # Start only PostgreSQL for backup
    log "Starting PostgreSQL for backup..."
    docker compose -f docker-compose.supabase.yml up -d db
    
    # Wait for database to be ready
    log "Waiting for PostgreSQL to be ready..."
    local retries=30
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
    
    log "PostgreSQL is ready, creating backups..."
    
    # Full database dump
    docker exec postgres pg_dumpall -U postgres > "$BACKUP_DIR/databases/postgres_full_dump.sql"
    log "✓ Full PostgreSQL dump created"
    
    # Individual database dumps
    local databases=$(docker exec postgres psql -U postgres -t -c "SELECT datname FROM pg_database WHERE datistemplate = false;")
    echo "$databases" | while read -r db; do
        db=$(echo "$db" | xargs)  # Trim whitespace
        if [ -n "$db" ]; then
            docker exec postgres pg_dump -U postgres -d "$db" > "$BACKUP_DIR/databases/postgres_${db}.sql"
            log "✓ Database '$db' dumped"
        fi
    done
    
    # Stop PostgreSQL
    docker compose -f docker-compose.supabase.yml down
    
    success "Database backups completed"
}

# Export service-specific data
export_service_data() {
    log "Exporting service-specific data..."
    
    # Start services needed for export
    docker compose up -d n8n ollama-cpu
    
    # Wait for services to be ready
    sleep 10
    
    # Export n8n data
    if docker ps | grep -q n8n; then
        log "Exporting n8n workflows and credentials..."
        mkdir -p "$BACKUP_DIR/exports/n8n"
        
        # Export workflows
        docker exec n8n n8n export:workflow --backup --output=/tmp/n8n-backup/ 2>/dev/null || warning "Failed to export n8n workflows"
        docker exec n8n n8n export:credentials --backup --output=/tmp/n8n-backup/ 2>/dev/null || warning "Failed to export n8n credentials"
        
        # Copy exports
        docker cp n8n:/tmp/n8n-backup/ "$BACKUP_DIR/exports/n8n/" 2>/dev/null || warning "Failed to copy n8n exports"
        
        log "✓ n8n data exported"
    fi
    
    # Export Ollama models list
    if docker ps | grep -q ollama; then
        log "Exporting Ollama models list..."
        docker exec ollama ollama list > "$BACKUP_DIR/exports/ollama-models.txt" 2>/dev/null || warning "Failed to export Ollama models list"
        log "✓ Ollama models list exported"
    fi
    
    # Stop services
    docker compose down
    
    success "Service data exported"
}

# Create migration summary
create_summary() {
    log "Creating migration summary..."
    
    cat > "$BACKUP_DIR/MIGRATION_SUMMARY.md" << EOF
# AI Stack Migration Backup Summary

**Backup Date:** $(date)
**Source Server:** $(hostname)
**Backup Location:** $BACKUP_DIR

## Backup Contents

### Configuration Files
- Complete project directory
- Environment variables (.env)
- Docker Compose files
- Caddy configuration
- Kong configuration
- SSL certificates

### Docker Volumes
$(ls -la "$BACKUP_DIR/volumes/" | grep -E "\.tar\.gz$" | wc -l) volumes backed up:
$(ls "$BACKUP_DIR/volumes/"*.tar.gz 2>/dev/null | xargs -n1 basename | sed 's/^/- /')

### Database Backups
- Full PostgreSQL dump
- Individual database dumps
$(ls "$BACKUP_DIR/databases/" | sed 's/^/- /')

### Service Exports
- n8n workflows and credentials
- Ollama models list

## Next Steps

1. Transfer this backup to the new server
2. Run the migration restore script
3. Validate all services and data
4. Update DNS and SSL certificates

## Backup Size
$(du -sh "$BACKUP_DIR" | cut -f1)

## Verification Commands
\`\`\`bash
# Verify volume backups
ls -la "$BACKUP_DIR/volumes/"

# Check database dumps
head -20 "$BACKUP_DIR/databases/postgres_full_dump.sql"

# Verify configuration files
ls -la "$BACKUP_DIR/configs/"
\`\`\`
EOF

    success "Migration summary created: $BACKUP_DIR/MIGRATION_SUMMARY.md"
}

# Main execution
main() {
    log "Starting AI Stack Migration Backup"
    log "Backup directory: $BACKUP_DIR"
    
    create_backup_structure
    backup_configs
    stop_services
    backup_volumes
    backup_databases
    export_service_data
    create_summary
    
    success "Migration backup completed successfully!"
    success "Backup location: $BACKUP_DIR"
    success "Log file: $LOG_FILE"
    
    echo ""
    echo -e "${GREEN}Next steps:${NC}"
    echo "1. Transfer backup to new server: rsync -avz --progress $BACKUP_DIR user@new-server:~/"
    echo "2. Run migration restore script on new server"
    echo "3. Validate all services and data"
}

# Run main function
main "$@"
