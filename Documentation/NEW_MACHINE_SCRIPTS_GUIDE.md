# 📚 Scripts Guide for New Machine (Infomaniak)

Complete guide to all available scripts and their usage on your new Infomaniak server after migration.

## 🚀 Migration Scripts (Already Used)

### ✅ `target-machine-setup.sh` 
**Status:** Used during migration
- Installed Docker, dependencies, and system prerequisites
- Restored all data, volumes, and configurations
- Started all services and validated installation

## 🔧 Core Management Scripts

### 1. **Environment Management**

#### `generate-env.sh` - Generate New Environment Configuration
```bash
./scripts/generate-env.sh
```
**Purpose:** Creates a complete `.env` file with secure secrets
**When to use:**
- Setting up fresh environment variables
- Rotating all secrets at once
- Creating backup environment configurations

**Features:**
- Generates 20+ unique secure secrets
- Maintains JWT coherence for Supabase
- Creates passwords for all services
- Includes safety checks and validation

#### `test-generate-env.sh` - Test Environment Generation
```bash
./scripts/test-generate-env.sh
```
**Purpose:** Dry-run test of environment generation without making changes
**When to use:** Before running the actual generate-env.sh script

### 2. **Security & Secret Management**

#### `rotate-supabase-secrets.sh` - Rotate Supabase Secrets
```bash
./scripts/rotate-supabase-secrets.sh
```
**Purpose:** Rotates all Supabase-related secrets and API keys
**When to use:**
- Regular security maintenance (monthly/quarterly)
- After suspected security breach
- Before production deployment

**What it rotates:**
- JWT_SECRET, ANON_KEY, SERVICE_ROLE_KEY
- SERVICE_ADMIN_ROLE_KEY
- All database passwords

#### `update-database-passwords.sh` - Update Database Passwords
```bash
./scripts/update-database-passwords.sh
```
**Purpose:** Updates PostgreSQL role passwords immediately
**When to use:**
- After rotating secrets
- When database authentication fails
- Manual password updates

#### `setup-rotation-cron.sh` - Setup Automated Rotation
```bash
./scripts/setup-rotation-cron.sh
```
**Purpose:** Sets up automated secret rotation via cron jobs
**When to use:** For production environments requiring regular rotation

### 3. **Stack Management**

#### `start-stack.sh` - Robust Stack Startup
```bash
./scripts/start-stack.sh
```
**Purpose:** Starts the complete AI stack with health checks and retry logic
**When to use:**
- Server reboots
- After maintenance
- When services fail to start normally

**Features:**
- Retry logic for failed services
- Health checks and validation
- Docker environment detection
- Graceful error handling

#### `backup.sh` - Create System Backup
```bash
./scripts/backup.sh
```
**Purpose:** Creates backups of critical data and configurations
**When to use:**
- Before major changes
- Regular backup schedule
- Before updates or migrations

### 4. **Deployment & Services**

#### `deploy-metabase.sh` - Deploy Metabase Analytics
```bash
./scripts/deploy-metabase.sh
```
**Purpose:** Specialized deployment script for Metabase business intelligence
**When to use:**
- Setting up Metabase for the first time
- Reconfiguring Metabase connections
- Troubleshooting Metabase issues

**Features:**
- Database initialization
- Connection configuration
- Dashboard setup
- User management

## 🧪 Testing & Validation Scripts

### `tests/` Directory
```bash
# Run all health checks
./scripts/tests/health-check.sh

# Test specific services
./scripts/tests/test-supabase.sh
./scripts/tests/test-ollama.sh
./scripts/tests/test-n8n.sh
```

**Available Tests:**
- **health-check.sh:** Complete system health validation
- **test-supabase.sh:** Supabase services and database connectivity
- **test-ollama.sh:** Ollama model availability and API
- **test-n8n.sh:** n8n workflow engine and automation
- **test-qdrant.sh:** Vector database operations
- **test-neo4j.sh:** Graph database connectivity

## 📋 Daily Operations Guide

### Morning Startup Routine
```bash
# 1. Check system status
make status

# 2. Start stack if needed
./scripts/start-stack.sh

# 3. Run health checks
./scripts/tests/health-check.sh

# 4. Check logs for issues
make logs
```

### Weekly Maintenance
```bash
# 1. Create backup
./scripts/backup.sh

# 2. Update Docker images
docker compose pull
make restart

# 3. Clean up system
docker system prune -f

# 4. Check disk space
df -h
```

### Monthly Security Tasks
```bash
# 1. Rotate secrets
./scripts/rotate-supabase-secrets.sh

# 2. Update passwords
./scripts/update-database-passwords.sh

# 3. Review logs
journalctl -u docker --since "1 month ago"

# 4. Update system packages
sudo apt update && sudo apt upgrade -y
```

## 🛠️ Makefile Commands

### Core Operations
```bash
make up          # Start complete stack
make down        # Stop all services  
make restart     # Restart all services
make status      # Show running containers
make logs        # View live logs from all services
```

### Environment Management
```bash
make env         # Generate/regenerate .env file
make refresh-env # Complete environment refresh
make init        # Initialize application
```

### Maintenance
```bash
make reset       # Complete cleanup (volumes, networks)
make clean       # Docker system cleanup
make test        # Run health checks
```

### Service-Specific
```bash
make crawl4ai-up # Start Crawl4AI service
make proxy-up    # Start Ollama cloud proxy
```

## 🔍 Troubleshooting Scripts

### Service Issues
```bash
# Check specific service
docker logs <service-name>

# Restart specific service
docker compose restart <service-name>

# Rebuild service
docker compose up -d --force-recreate <service-name>
```

### Database Issues
```bash
# Check PostgreSQL
docker exec postgres pg_isready -U postgres

# Access PostgreSQL shell
docker exec -it postgres psql -U postgres

# Update passwords if needed
./scripts/update-database-passwords.sh
```

### Network Issues
```bash
# Check network
docker network ls | grep ai_services

# Recreate network if needed
docker network rm ai_services_network
docker network create ai_services_network
make restart
```

## 📊 Monitoring & Analytics

### Service URLs (Update with your domain)
- **Open WebUI:** `https://webui.yourdomain.com`
- **n8n Automation:** `https://n8n.yourdomain.com`
- **Flowise AI:** `https://flowise.yourdomain.com`
- **Supabase Studio:** `https://supabase.yourdomain.com`
- **Metabase Analytics:** `https://metabase.yourdomain.com`
- **Qdrant Vector DB:** `https://qdrant.yourdomain.com`
- **Neo4j Graph DB:** `https://neo4j.yourdomain.com`

### Monitoring Commands
```bash
# Resource usage
htop
docker stats

# Disk usage
df -h
du -sh ~/ai-stack

# Service status
docker ps
docker compose ps

# Network status
docker network ls
netstat -tlnp
```

## 🔐 Security Best Practices

### Regular Security Tasks
1. **Monthly Secret Rotation**
   ```bash
   ./scripts/rotate-supabase-secrets.sh
   ```

2. **Backup Verification**
   ```bash
   ./scripts/backup.sh
   # Verify backup integrity
   ```

3. **Log Review**
   ```bash
   # Check for suspicious activity
   journalctl -u docker --since "1 week ago" | grep -i error
   ```

4. **Update Management**
   ```bash
   # System updates
   sudo apt update && sudo apt upgrade -y
   
   # Docker image updates
   docker compose pull
   make restart
   ```

### Access Control
- **Firewall Status:** `sudo ufw status`
- **SSH Security:** Review `/etc/ssh/sshd_config`
- **Docker Security:** Regular image updates
- **SSL Certificates:** Automatic via Caddy

## 📈 Performance Optimization

### Resource Monitoring
```bash
# CPU and Memory
htop
free -h

# Docker resource usage
docker stats --no-stream

# Disk I/O
iotop
```

### Optimization Scripts
```bash
# Clean up Docker
docker system prune -f

# Optimize PostgreSQL
# (Manual tuning in docker-compose.supabase.yml)

# Monitor logs for performance issues
make logs | grep -i "slow\|timeout\|error"
```

## 🆘 Emergency Procedures

### Service Recovery
```bash
# 1. Stop all services
make down

# 2. Check system resources
htop
df -h

# 3. Start core services only
docker compose -f docker-compose.supabase.yml up -d db
docker compose up -d caddy redis

# 4. Gradually start other services
./scripts/start-stack.sh
```

### Data Recovery
```bash
# 1. Check volume integrity
docker volume ls
docker volume inspect <volume-name>

# 2. Restore from backup if needed
./scripts/backup.sh --restore

# 3. Verify data integrity
./scripts/tests/health-check.sh
```

### Complete Reset (Last Resort)
```bash
# WARNING: This will delete all data
make reset

# Restore from migration backup
cd ~/migration
./target-machine-setup.sh
```

---

## 📞 Support Resources

### Log Locations
- **Migration logs:** `~/migration/migration_restore_*.log`
- **Service logs:** `docker logs <service-name>`
- **System logs:** `journalctl -u docker`

### Configuration Files
- **Environment:** `.env`
- **Docker Compose:** `docker-compose*.yml`
- **Reverse Proxy:** `Caddyfile`
- **API Gateway:** `kong.yml`

### Documentation
- **Project docs:** `Documentation/`
- **Migration guide:** `MIGRATION_GUIDE.md`
- **Developer context:** `Documentation/developer_context.md`

**Your AI stack is fully operational with comprehensive management tools! 🚀**
