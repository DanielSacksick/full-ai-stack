#!/bin/bash

# Source Machine Complete Backup Script (DigitalOcean)
# Backs up entire AI stack for migration to Infomaniak

set -euo pipefail

BACKUP_DIR="$HOME/ai-stack-migration"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
LOG_FILE="$BACKUP_DIR/backup_$TIMESTAMP.log"
PROJECT_DIR="$(pwd)"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log() { echo -e "${BLUE}[$(date +'%H:%M:%S')]${NC} $1" | tee -a "$LOG_FILE"; }
error() { echo -e "${RED}[ERROR]${NC} $1" | tee -a "$LOG_FILE"; exit 1; }
success() { echo -e "${GREEN}[SUCCESS]${NC} $1" | tee -a "$LOG_FILE"; }
warning() { echo -e "${YELLOW}[WARNING]${NC} $1" | tee -a "$LOG_FILE"; }

# Create backup structure
create_backup_structure() {
    # Create backup directory first (before logging)
    mkdir -p "$BACKUP_DIR"/{volumes,configs,databases,exports,transfer}
    log "Creating backup directory: $BACKUP_DIR"
    success "Backup structure created"
}

# Backup all configurations
backup_configurations() {
    log "Backing up all configuration files..."
    
    # Copy entire project
    cp -r "$PROJECT_DIR" "$BACKUP_DIR/configs/"
    
    # Create config archive for transfer
    log "Creating configuration archive..."
    tar -czf "$BACKUP_DIR/transfer/configs.tar.gz" -C "$BACKUP_DIR" configs/ || error "Failed to create config archive"
    
    success "Configuration files backed up ($(du -sh "$BACKUP_DIR/configs" | cut -f1))"
}

# Stop all services gracefully
stop_all_services() {
    log "Stopping all services gracefully..."
    
    # Stop main stack
    if docker compose ps -q >/dev/null 2>&1; then
        log "Stopping main stack..."
        docker compose down --timeout 60
    fi
    
    # Stop Supabase stack
    if docker compose -f docker-compose.supabase.yml ps -q >/dev/null 2>&1; then
        log "Stopping Supabase stack..."
        docker compose -f docker-compose.supabase.yml down --timeout 60
    fi
    
    # Stop any other compose files
    for compose_file in docker-compose*.yml; do
        if [ -f "$compose_file" ] && [ "$compose_file" != "docker-compose.yml" ] && [ "$compose_file" != "docker-compose.supabase.yml" ]; then
            log "Stopping $compose_file..."
            docker compose -f "$compose_file" down --timeout 30 2>/dev/null || true
        fi
    done
    
    success "All services stopped"
}

# Backup Docker volumes
backup_volumes() {
    log "Backing up Docker volumes..."
    
    local volumes=$(docker volume ls --format "{{.Name}}" | grep -E "(local-package-v3|supabase|metabase)" || true)
    
    if [ -z "$volumes" ]; then
        warning "No project volumes found"
        return
    fi
    
    local total=$(echo "$volumes" | wc -l)
    local current=0
    
    echo "$volumes" | while read -r volume; do
        current=$((current + 1))
        log "Backing up volume $current/$total: $volume"
        
        # Create volume backup
        docker run --rm \
            -v "$volume:/source:ro" \
            -v "$BACKUP_DIR/volumes:/backup" \
            alpine:latest \
            tar czf "/backup/${volume}.tar.gz" -C /source .
        
        # Verify backup
        if [ -f "$BACKUP_DIR/volumes/${volume}.tar.gz" ]; then
            local size=$(du -h "$BACKUP_DIR/volumes/${volume}.tar.gz" | cut -f1)
            log "✓ $volume backed up ($size)"
        else
            error "Failed to backup volume: $volume"
        fi
    done
    
    # Create volumes archive for transfer
    tar -czf "$BACKUP_DIR/transfer/volumes.tar.gz" -C "$BACKUP_DIR" volumes/
    
    success "Volume backups completed ($(du -sh "$BACKUP_DIR/volumes" | cut -f1))"
}

# Backup databases
backup_databases() {
    log "Backing up databases..."
    
    # Start only PostgreSQL for backup
    log "Starting PostgreSQL for backup..."
    docker compose -f docker-compose.supabase.yml up -d db
    
    # Wait for PostgreSQL to be ready
    log "Waiting for PostgreSQL..."
    local retries=30
    while [ $retries -gt 0 ]; do
        if docker exec postgres pg_isready -U postgres >/dev/null 2>&1; then
            break
        fi
        sleep 2
        retries=$((retries - 1))
    done
    
    [ $retries -eq 0 ] && error "PostgreSQL failed to start"
    
    log "PostgreSQL ready, creating dumps..."
    
    # Full database dump
    docker exec postgres pg_dumpall -U postgres > "$BACKUP_DIR/databases/full_dump.sql"
    log "✓ Full database dump created"
    
    # Individual database dumps
    docker exec postgres psql -U postgres -t -c "SELECT datname FROM pg_database WHERE datistemplate = false;" | \
    while read -r db; do
        db=$(echo "$db" | xargs)
        if [ -n "$db" ]; then
            docker exec postgres pg_dump -U postgres -d "$db" > "$BACKUP_DIR/databases/${db}.sql"
            log "✓ Database '$db' dumped"
        fi
    done
    
    # Backup Metabase database if exists
    if docker ps -a | grep -q metabase; then
        log "Backing up Metabase database..."
        docker exec metabase pg_dump -U metabase -h db metabase > "$BACKUP_DIR/databases/metabase.sql" 2>/dev/null || warning "Metabase database backup failed"
    fi
    
    # Stop PostgreSQL
    docker compose -f docker-compose.supabase.yml down
    
    # Create database archive for transfer
    tar -czf "$BACKUP_DIR/transfer/databases.tar.gz" -C "$BACKUP_DIR" databases/
    
    success "Database backups completed ($(du -sh "$BACKUP_DIR/databases" | cut -f1))"
}

# Export service-specific data
export_services() {
    log "Exporting service-specific data..."
    
    # Start needed services for export
    log "Starting services for data export..."
    docker compose up -d n8n ollama-cpu metabase 2>/dev/null || true
    sleep 15
    
    # Export n8n workflows and credentials
    if docker ps | grep -q n8n; then
        log "Exporting n8n data..."
        mkdir -p "$BACKUP_DIR/exports/n8n"
        
        # Export workflows
        docker exec n8n n8n export:workflow --backup --output=/tmp/backup/ 2>/dev/null || warning "n8n workflow export failed"
        docker exec n8n n8n export:credentials --backup --output=/tmp/backup/ 2>/dev/null || warning "n8n credentials export failed"
        
        # Copy exports
        docker cp n8n:/tmp/backup/ "$BACKUP_DIR/exports/n8n/" 2>/dev/null || warning "Failed to copy n8n exports"
        log "✓ n8n data exported"
    else
        warning "n8n not running, skipping export"
    fi
    
    # Export Ollama models list
    if docker ps | grep -q ollama; then
        log "Exporting Ollama models list..."
        docker exec ollama ollama list > "$BACKUP_DIR/exports/ollama-models.txt" 2>/dev/null || warning "Ollama export failed"
        log "✓ Ollama models list exported"
    else
        warning "Ollama not running, skipping export"
    fi
    
    # Export Metabase settings
    if docker ps | grep -q metabase; then
        log "Exporting Metabase configuration..."
        mkdir -p "$BACKUP_DIR/exports/metabase"
        # Note: Metabase settings are in the database, but we can export environment config
        docker inspect metabase | jq '.[0].Config.Env' > "$BACKUP_DIR/exports/metabase/env-config.json" 2>/dev/null || warning "Metabase config export failed"
        log "✓ Metabase configuration exported"
    else
        warning "Metabase not running, skipping export"
    fi
    
    # Stop services
    docker compose down 2>/dev/null || true
    
    # Create exports archive for transfer
    tar -czf "$BACKUP_DIR/transfer/exports.tar.gz" -C "$BACKUP_DIR" exports/
    
    success "Service exports completed"
}

# Create transfer package and instructions
create_transfer_package() {
    log "Creating transfer package..."
    
    cd "$BACKUP_DIR/transfer"
    
    # Create migration info file
    cat > migration-info.txt << EOF
AI Stack Migration Package
==========================

Source Server: $(hostname)
Source IP: $(curl -s ifconfig.me 2>/dev/null || echo "Unknown")
Backup Date: $(date)
Backup Size: $(du -sh "$BACKUP_DIR" | cut -f1)
Project Path: $PROJECT_DIR

Package Contents:
- configs.tar.gz: All configuration files and project code
- volumes.tar.gz: Docker volume data (models, databases, configs)
- databases.tar.gz: PostgreSQL database dumps (including Metabase)
- exports.tar.gz: Service-specific exports (n8n workflows, Ollama models, Metabase config)

Transfer Instructions:
1. Copy this entire directory to target server:
   rsync -avz --progress $BACKUP_DIR/transfer/ user@target-server:~/migration/

2. On target server, run:
   chmod +x target-machine-setup.sh
   ./target-machine-setup.sh

Verification:
- Check checksums.sha256 after transfer
- Verify all .tar.gz files are present
- Ensure migration-info.txt is readable

Support:
- Backup log: $LOG_FILE
- Project documentation: configs/local-package-v3-clean/Documentation/
EOF
    
    # Create checksums for verification
    log "Creating checksums..."
    sha256sum *.tar.gz > checksums.sha256
    
    # Create transfer script for convenience
    cat > transfer-to-target.sh << 'EOF'
#!/bin/bash
# Transfer script - run on source machine

if [ $# -ne 2 ]; then
    echo "Usage: $0 <target-user> <target-host>"
    echo "Example: $0 root target-server.com"
    exit 1
fi

TARGET_USER="$1"
TARGET_HOST="$2"
SOURCE_DIR="$(dirname "$0")"

echo "Transferring migration package to $TARGET_USER@$TARGET_HOST..."
rsync -avz --progress "$SOURCE_DIR/" "$TARGET_USER@$TARGET_HOST:~/migration/"

echo "Transfer complete! On target server, run:"
echo "cd ~/migration && chmod +x target-machine-setup.sh && ./target-machine-setup.sh"
EOF
    
    chmod +x transfer-to-target.sh
    
    success "Transfer package ready at: $BACKUP_DIR/transfer/"
}

# Generate summary report
generate_summary() {
    log "Generating migration summary..."
    
    cat > "$BACKUP_DIR/MIGRATION_SUMMARY.md" << EOF
# AI Stack Migration Summary

## Source Machine Details
- **Hostname:** $(hostname)
- **IP Address:** $(curl -s ifconfig.me 2>/dev/null || echo "Unknown")
- **Backup Date:** $(date)
- **Project Path:** $PROJECT_DIR

## Backup Statistics
- **Total Size:** $(du -sh "$BACKUP_DIR" | cut -f1)
- **Configurations:** $(du -sh "$BACKUP_DIR/configs" | cut -f1)
- **Docker Volumes:** $(du -sh "$BACKUP_DIR/volumes" | cut -f1)
- **Databases:** $(du -sh "$BACKUP_DIR/databases" | cut -f1)
- **Service Exports:** $(du -sh "$BACKUP_DIR/exports" | cut -f1)

## Docker Volumes Backed Up
$(ls -la "$BACKUP_DIR/volumes/"*.tar.gz 2>/dev/null | wc -l) volumes:
$(ls "$BACKUP_DIR/volumes/"*.tar.gz 2>/dev/null | xargs -n1 basename | sed 's/\.tar\.gz$//' | sed 's/^/- /' || echo "No volumes found")

## Database Backups
$(ls "$BACKUP_DIR/databases/"*.sql 2>/dev/null | wc -l) database dumps:
$(ls "$BACKUP_DIR/databases/"*.sql 2>/dev/null | xargs -n1 basename | sed 's/\.sql$//' | sed 's/^/- /' || echo "No databases found")

## Next Steps
1. **Transfer to target server:**
   \`\`\`bash
   cd $BACKUP_DIR/transfer
   ./transfer-to-target.sh <user> <target-host>
   \`\`\`

2. **On target server:**
   \`\`\`bash
   cd ~/migration
   chmod +x target-machine-setup.sh
   ./target-machine-setup.sh
   \`\`\`

3. **Verify migration:**
   - Check all services are running
   - Test functionality
   - Update DNS records

## Files for Transfer
$(ls -la "$BACKUP_DIR/transfer/")
EOF
    
    success "Migration summary created: $BACKUP_DIR/MIGRATION_SUMMARY.md"
}

# Main execution
main() {
    echo -e "${GREEN}🚀 AI Stack Migration Backup (Source Machine)${NC}"
    echo "=============================================="
    echo "Project: $PROJECT_DIR"
    echo "Backup: $BACKUP_DIR"
    echo "Log: $LOG_FILE"
    echo ""
    
    create_backup_structure
    backup_configurations
    stop_all_services
    backup_volumes
    backup_databases
    export_services
    create_transfer_package
    generate_summary
    
    echo ""
    echo -e "${GREEN}✅ Backup Complete!${NC}"
    echo ""
    echo -e "${YELLOW}📦 Transfer Package Location:${NC}"
    echo "$BACKUP_DIR/transfer/"
    echo ""
    echo -e "${YELLOW}📋 Quick Transfer Command:${NC}"
    echo "cd $BACKUP_DIR/transfer && ./transfer-to-target.sh <user> <target-host>"
    echo ""
    echo -e "${BLUE}📊 Backup Statistics:${NC}"
    echo "Total Size: $(du -sh "$BACKUP_DIR" | cut -f1)"
    echo "Files: $(find "$BACKUP_DIR/transfer" -name "*.tar.gz" | wc -l) archives"
    echo "Log: $LOG_FILE"
}

main "$@"