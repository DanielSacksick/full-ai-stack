#!/bin/bash

# Target Machine Setup and Restore Script (Infomaniak)
# Installs prerequisites and restores AI stack from migration backup

set -euo pipefail

MIGRATION_DIR="$HOME/migration"
INSTALL_DIR="$HOME/ai-stack"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
LOG_FILE="./migration_restore_$TIMESTAMP.log"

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

# Check if running as root or with sudo
check_privileges() {
    if [ "$EUID" -ne 0 ]; then
        log "This script requires root privileges for system installation"
        log "Please run with sudo: sudo $0"
        exit 1
    fi
    success "Running with root privileges"
}

# Detect OS and package manager
detect_os() {
    log "Detecting operating system..."
    
    if [ -f /etc/os-release ]; then
        . /etc/os-release
        OS=$ID
        VERSION=$VERSION_ID
        log "Detected OS: $PRETTY_NAME"
    else
        error "Cannot detect operating system"
    fi
    
    # Set package manager
    case $OS in
        ubuntu|debian)
            PKG_MANAGER="apt"
            PKG_UPDATE="apt update"
            PKG_INSTALL="apt install -y"
            ;;
        centos|rhel|fedora)
            PKG_MANAGER="yum"
            PKG_UPDATE="yum update -y"
            PKG_INSTALL="yum install -y"
            ;;
        *)
            error "Unsupported operating system: $OS"
            ;;
    esac
    
    success "Package manager: $PKG_MANAGER"
}

# Update system packages
update_system() {
    log "Updating system packages..."
    $PKG_UPDATE
    success "System packages updated"
}

# Install Docker
install_docker() {
    log "Installing Docker..."
    
    if command -v docker &> /dev/null; then
        log "Docker already installed: $(docker --version)"
        return
    fi
    
    # Install Docker using official script
    curl -fsSL https://get.docker.com -o get-docker.sh
    sh get-docker.sh
    
    # Add current user to docker group
    usermod -aG docker $SUDO_USER 2>/dev/null || usermod -aG docker $(whoami)
    
    # Start and enable Docker
    systemctl start docker
    systemctl enable docker
    
    success "Docker installed: $(docker --version)"
}

# Install Docker Compose
install_docker_compose() {
    log "Installing Docker Compose..."
    
    if docker compose version &> /dev/null; then
        log "Docker Compose already available: $(docker compose version)"
        return
    fi
    
    # Install Docker Compose plugin
    local compose_version=$(curl -s https://api.github.com/repos/docker/compose/releases/latest | grep '"tag_name":' | sed -E 's/.*"([^"]+)".*/\1/')
    curl -L "https://github.com/docker/compose/releases/download/${compose_version}/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose
    chmod +x /usr/local/bin/docker-compose
    
    success "Docker Compose installed: $(docker-compose --version)"
}

# Install additional tools
install_tools() {
    log "Installing additional tools..."
    
    case $PKG_MANAGER in
        apt)
            $PKG_INSTALL curl wget git rsync unzip htop nano vim jq
            ;;
        yum)
            $PKG_INSTALL curl wget git rsync unzip htop nano vim jq
            ;;
    esac
    
    success "Additional tools installed"
}

# Configure firewall
configure_firewall() {
    log "Configuring firewall..."
    
    if command -v ufw &> /dev/null; then
        # Ubuntu/Debian firewall
        ufw --force enable
        ufw allow ssh
        ufw allow 80/tcp
        ufw allow 443/tcp
        ufw allow 22/tcp
        success "UFW firewall configured"
    elif command -v firewall-cmd &> /dev/null; then
        # CentOS/RHEL firewall
        systemctl start firewalld
        systemctl enable firewalld
        firewall-cmd --permanent --add-service=ssh
        firewall-cmd --permanent --add-service=http
        firewall-cmd --permanent --add-service=https
        firewall-cmd --reload
        success "Firewalld configured"
    else
        warning "No firewall detected, manual configuration may be needed"
    fi
}

# Verify migration files
verify_migration_files() {
    log "Verifying migration files..."
    
    if [ ! -d "$MIGRATION_DIR" ]; then
        error "Migration directory not found: $MIGRATION_DIR"
    fi
    
    cd "$MIGRATION_DIR"
    
    # Check required files
    local required_files=("configs.tar.gz" "volumes.tar.gz" "databases.tar.gz" "exports.tar.gz" "checksums.sha256")
    for file in "${required_files[@]}"; do
        if [ ! -f "$file" ]; then
            error "Required file missing: $file"
        fi
        log "✓ Found: $file"
    done
    
    # Verify checksums
    log "Verifying checksums..."
    if sha256sum -c checksums.sha256; then
        success "All checksums verified"
    else
        error "Checksum verification failed"
    fi
}

# Extract migration files
extract_migration_files() {
    log "Extracting migration files..."
    
    cd "$MIGRATION_DIR"
    
    # Create extraction directory
    mkdir -p extracted
    
    # Extract all archives
    local archives=("configs.tar.gz" "volumes.tar.gz" "databases.tar.gz" "exports.tar.gz")
    for archive in "${archives[@]}"; do
        log "Extracting: $archive"
        tar -xzf "$archive" -C extracted/
    done
    
    success "Migration files extracted to: $MIGRATION_DIR/extracted/"
}

# Setup project directory
setup_project() {
    log "Setting up project directory..."
    
    # Create installation directory
    mkdir -p "$INSTALL_DIR"
    
    # Copy project files
    cp -r "$MIGRATION_DIR/extracted/configs/local-package-v3-clean/"* "$INSTALL_DIR/"
    
    # Set proper ownership
    chown -R $SUDO_USER:$SUDO_USER "$INSTALL_DIR" 2>/dev/null || chown -R $(whoami):$(whoami) "$INSTALL_DIR"
    
    cd "$INSTALL_DIR"
    
    success "Project directory setup at: $INSTALL_DIR"
}

# Create Docker network
create_docker_network() {
    log "Creating Docker network..."
    
    if docker network ls | grep -q ai_services_network; then
        log "Network already exists: ai_services_network"
    else
        docker network create ai_services_network
        success "Created network: ai_services_network"
    fi
}

# Restore Docker volumes
restore_volumes() {
    log "Restoring Docker volumes..."
    
    local volume_dir="$MIGRATION_DIR/extracted/volumes"
    
    if [ ! -d "$volume_dir" ]; then
        error "Volume directory not found: $volume_dir"
    fi
    
    # Restore each volume
    for volume_backup in "$volume_dir"/*.tar.gz; do
        if [ -f "$volume_backup" ]; then
            local volume_name=$(basename "$volume_backup" .tar.gz)
            log "Restoring volume: $volume_name"
            
            # Create volume
            docker volume create "$volume_name" >/dev/null
            
            # Restore data
            docker run --rm \
                -v "$volume_name:/target" \
                -v "$volume_dir:/backup:ro" \
                alpine:latest \
                tar xzf "/backup/$(basename "$volume_backup")" -C /target
            
            log "✓ Volume restored: $volume_name"
        fi
    done
    
    success "All volumes restored"
}

# Restore databases
restore_databases() {
    log "Restoring databases..."
    
    local db_dir="$MIGRATION_DIR/extracted/databases"
    
    if [ ! -f "$db_dir/full_dump.sql" ]; then
        error "Database dump not found: $db_dir/full_dump.sql"
    fi
    
    cd "$INSTALL_DIR"
    
    # Start PostgreSQL only
    log "Starting PostgreSQL for restore..."
    docker compose -f docker-compose.supabase.yml up -d db
    
    # Wait for PostgreSQL
    log "Waiting for PostgreSQL to be ready..."
    local retries=60
    while [ $retries -gt 0 ]; do
        if docker exec postgres pg_isready -U postgres >/dev/null 2>&1; then
            break
        fi
        sleep 2
        retries=$((retries - 1))
    done
    
    [ $retries -eq 0 ] && error "PostgreSQL failed to start"
    
    # Restore database
    log "Restoring database from dump..."
    docker exec -i postgres psql -U postgres < "$db_dir/full_dump.sql"
    
    # Verify restoration
    local db_count=$(docker exec postgres psql -U postgres -t -c "SELECT count(*) FROM pg_database WHERE datistemplate = false;" | xargs)
    log "✓ Database restored with $db_count databases"
    
    success "Database restoration completed"
}

# Update environment configuration
update_environment() {
    log "Updating environment configuration..."
    
    cd "$INSTALL_DIR"
    
    if [ ! -f ".env" ]; then
        warning ".env file not found, creating from example"
        if [ -f ".env.example" ]; then
            cp .env.example .env
        else
            error "No .env or .env.example file found"
        fi
    fi
    
    # Backup original
    cp .env .env.backup
    
    # Interactive domain update
    echo ""
    echo -e "${YELLOW}🔧 Environment Configuration${NC}"
    echo "Current hostnames in .env:"
    grep -E "HOSTNAME=" .env | head -5
    echo ""
    
    read -p "Enter your new domain (e.g., yourdomain.com): " new_domain
    
    if [ -n "$new_domain" ]; then
        # Extract old domain pattern
        local old_domain=$(grep -E "HOSTNAME=" .env | head -1 | sed 's/.*=.*\.\([^.]*\.[^.]*\)$/\1/' || echo "")
        
        if [ -n "$old_domain" ]; then
            log "Updating domain from '$old_domain' to '$new_domain'"
            sed -i "s/$old_domain/$new_domain/g" .env
        fi
    fi
    
    success "Environment configuration updated"
}

# Start services gradually
start_services() {
    log "Starting services gradually..."
    
    cd "$INSTALL_DIR"
    
    # Start core infrastructure
    log "Starting core infrastructure..."
    docker compose -f docker-compose.supabase.yml up -d db kong
    sleep 15
    
    # Start main infrastructure
    log "Starting main infrastructure..."
    docker compose up -d caddy redis
    sleep 10
    
    # Start data services
    log "Starting data services..."
    docker compose up -d qdrant neo4j
    sleep 15
    
    # Start AI services
    log "Starting AI services..."
    docker compose up -d ollama-cpu open-webui
    sleep 15
    
    # Start automation services
    log "Starting automation services..."
    docker compose up -d n8n flowise
    sleep 15
    
    # Start analytics services
    log "Starting analytics services..."
    docker compose up -d metabase
    sleep 10
    
    # Start all remaining services
    log "Starting remaining services..."
    docker compose up -d
    docker compose -f docker-compose.supabase.yml up -d
    
    success "All services started"
}

# Validate installation
validate_installation() {
    log "Validating installation..."
    
    cd "$INSTALL_DIR"
    
    # Wait for services to stabilize
    sleep 30
    
    local errors=0
    
    # Check database
    if docker exec postgres psql -U postgres -c "\l" >/dev/null 2>&1; then
        log "✓ PostgreSQL is accessible"
    else
        warning "✗ PostgreSQL validation failed"
        errors=$((errors + 1))
    fi
    
    # Check key services
    local services=("caddy" "redis" "qdrant" "neo4j" "open-webui" "n8n" "flowise" "metabase")
    for service in "${services[@]}"; do
        if docker ps | grep -q "$service"; then
            log "✓ $service is running"
        else
            warning "✗ $service is not running"
            errors=$((errors + 1))
        fi
    done
    
    # Test HTTP endpoints
    local endpoints=(
        "http://localhost:3000"
        "http://localhost:5678"
        "http://localhost:3001"
        "http://localhost:6333"
        "http://localhost:7474"
        "http://localhost:3003"
    )
    
    for endpoint in "${endpoints[@]}"; do
        if curl -f -s "$endpoint" >/dev/null 2>&1; then
            log "✓ $endpoint is accessible"
        else
            warning "✗ $endpoint is not accessible"
            errors=$((errors + 1))
        fi
    done
    
    if [ $errors -eq 0 ]; then
        success "All validation checks passed!"
    else
        warning "$errors validation issues found"
    fi
    
    return $errors
}

# Create completion summary
create_completion_summary() {
    log "Creating completion summary..."
    
    cat > "$INSTALL_DIR/MIGRATION_COMPLETE.md" << EOF
# 🎉 AI Stack Migration Complete!

**Migration Date:** $(date)
**Target Server:** $(hostname)
**Installation Path:** $INSTALL_DIR

## ✅ Migration Status: COMPLETE

### Services Running
$(docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}" | head -20)

### 🔗 Service URLs (Update DNS)
- **Open WebUI:** http://localhost:3000
- **n8n Automation:** http://localhost:5678  
- **Flowise AI:** http://localhost:3001
- **Supabase Studio:** http://localhost:3002
- **Metabase Analytics:** http://localhost:3003
- **Qdrant Vector DB:** http://localhost:6333
- **Neo4j Graph DB:** http://localhost:7474

### 📋 Next Steps

1. **Update DNS Records**
   - Point your domains to this server's IP
   - Update A/AAAA records for all hostnames in .env

2. **SSL Certificates**
   - Caddy will automatically obtain Let's Encrypt certificates
   - Verify HTTPS works for all domains

3. **Test Functionality**
   - Login to Open WebUI and test chat
   - Check n8n workflows are imported
   - Verify Ollama models are available
   - Test database connections

4. **Security Review**
   - Change default passwords
   - Review firewall settings
   - Update API keys if needed

### 🛠️ Management Commands
\`\`\`bash
# View all logs
make logs

# Check service status  
make status

# Run health checks
make test

# Restart services
make restart

# Stop all services
make down
\`\`\`

### 🆘 Troubleshooting
If services fail to start:
1. Check logs: \`docker logs <service-name>\`
2. Verify volumes: \`docker volume ls\`
3. Check environment: \`cat .env\`
4. Restart: \`docker compose restart <service>\`

### 📊 Migration Statistics
- **Installation Path:** $INSTALL_DIR
- **Docker Volumes:** $(docker volume ls | grep -c local-package) volumes restored
- **Services Running:** $(docker ps | wc -l) containers
- **Log File:** $LOG_FILE

---
**Migration completed successfully! 🚀**
EOF

    success "Migration summary created: $INSTALL_DIR/MIGRATION_COMPLETE.md"
}

# Main execution
main() {
    echo -e "${GREEN}🚀 AI Stack Setup & Restore (Target Machine)${NC}"
    echo "=============================================="
    echo "Migration: $MIGRATION_DIR"
    echo "Install: $INSTALL_DIR"
    echo "Log: $LOG_FILE"
    echo ""
    
    # System setup phase
    echo -e "${BLUE}📦 Phase 1: System Setup${NC}"
    check_privileges
    detect_os
    update_system
    install_docker
    install_docker_compose
    install_tools
    configure_firewall
    
    # Migration phase
    echo -e "${BLUE}📥 Phase 2: Migration Restore${NC}"
    verify_migration_files
    extract_migration_files
    setup_project
    create_docker_network
    restore_volumes
    restore_databases
    update_environment
    
    # Service startup phase
    echo -e "${BLUE}🚀 Phase 3: Service Startup${NC}"
    start_services
    
    # Validation phase
    echo -e "${BLUE}✅ Phase 4: Validation${NC}"
    validate_installation
    create_completion_summary
    
    echo ""
    echo -e "${GREEN}🎉 Migration Complete!${NC}"
    echo ""
    echo -e "${YELLOW}📋 Next Steps:${NC}"
    echo "1. Update DNS records to point to this server"
    echo "2. Test all services: Open WebUI, n8n, Flowise"
    echo "3. Verify data integrity and functionality"
    echo "4. Update SSL certificates if needed"
    echo ""
    echo -e "${BLUE}📊 Quick Status:${NC}"
    echo "Installation: $INSTALL_DIR"
    echo "Services: $(docker ps | wc -l) containers running"
    echo "Summary: $INSTALL_DIR/MIGRATION_COMPLETE.md"
    echo "Log: $LOG_FILE"
}

# Check if migration directory exists
if [ ! -d "$MIGRATION_DIR" ]; then
    echo -e "${RED}Error: Migration directory not found: $MIGRATION_DIR${NC}"
    echo ""
    echo "Please ensure you have transferred the migration files:"
    echo "rsync -avz --progress user@source-server:~/ai-stack-migration/transfer/ ~/migration/"
    echo ""
    exit 1
fi

# Run main function
main "$@"
