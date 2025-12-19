# 🚀 AI Stack Migration Guide: DigitalOcean → Infomaniak

Complete migration guide for transferring your entire AI infrastructure stack safely between servers.

## 📋 Overview

This migration process ensures **zero data loss** and preserves all:
- **Docker volumes** (Ollama models, n8n workflows, databases, configs)
- **PostgreSQL databases** (Supabase tables, user data, metadata)
- **Service configurations** (Open WebUI settings, Flowise workflows)
- **SSL certificates** and environment variables
- **Cached data** and embeddings

## 🖥️ Source Machine (DigitalOcean)

### Step 1: Run Backup Script
```bash
cd /root/local-stack/local-package-v3-main/local-package-v3-clean
./scripts/source-machine-backup.sh
```

**What it does:**
- ✅ Stops all services gracefully
- ✅ Backs up all Docker volumes (models, workflows, databases)
- ✅ Creates PostgreSQL dumps (full + individual databases)
- ✅ Exports n8n workflows and credentials
- ✅ Archives all configuration files
- ✅ Creates transfer package with checksums

**Output:** `~/ai-stack-migration/transfer/` directory ready for transfer

### Step 2: Transfer to Target Server
```bash
cd ~/ai-stack-migration/transfer
./transfer-to-target.sh <user> <target-host>

# Example:
./transfer-to-target.sh root infomaniak-server.com
```

**Alternative manual transfer:**
```bash
rsync -avz --progress ~/ai-stack-migration/transfer/ user@target-server:~/migration/
```

## 🖥️ Target Machine (Infomaniak)

### Step 1: Run Setup Script
```bash
# On the target server
cd ~/migration
sudo ./target-machine-setup.sh
```

**What it does:**
- ✅ Installs Docker & Docker Compose
- ✅ Installs system dependencies
- ✅ Configures firewall
- ✅ Verifies migration files & checksums
- ✅ Restores all Docker volumes
- ✅ Restores PostgreSQL databases
- ✅ Updates environment configuration
- ✅ Starts all services gradually
- ✅ Validates installation

## 📊 Migration Contents

### Critical Data Preserved
| Component | Size Est. | Description |
|-----------|-----------|-------------|
| **Ollama Models** | 4-20GB | Downloaded LLM models (qwen2.5, phi3, etc.) |
| **PostgreSQL DB** | 100MB-2GB | Supabase tables, auth, user data |
| **n8n Workflows** | 10-100MB | Automation workflows, credentials |
| **Open WebUI** | 50-500MB | Chat histories, model configs |
| **Qdrant Vectors** | 100MB-5GB | Vector embeddings, similarity data |
| **Neo4j Graph** | 10-500MB | Graph database relationships |
| **Flowise Flows** | 10-100MB | Visual AI workflow configurations |
| **Metabase Analytics** | 50-200MB | BI dashboards, reports, user data |

### Configuration Files
- Environment variables (`.env`)
- Docker Compose configurations
- Caddy reverse proxy settings
- Kong API gateway configuration
- SSL certificates (Neo4j)

## 🔧 Post-Migration Steps

### 1. Update DNS Records
Point your domains to the new server:
```bash
# Update A records for:
# - n8n.yourdomain.com
# - webui.yourdomain.com  
# - flowise.yourdomain.com
# - supabase.yourdomain.com
# - qdrant.yourdomain.com
# - neo4j.yourdomain.com
```

### 2. Verify Services
```bash
cd ~/ai-stack
make status  # Check all containers
make test    # Run health checks
make logs    # View service logs
```

### 3. Test Functionality
- **Open WebUI:** http://localhost:3000 - Test chat with models
- **n8n:** http://localhost:5678 - Verify workflows imported
- **Flowise:** http://localhost:3001 - Check AI flows
- **Supabase Studio:** http://localhost:3002 - Verify database data
- **Metabase:** http://localhost:3003 - Test analytics dashboards

### 4. SSL Certificates
Caddy will automatically obtain new Let's Encrypt certificates once DNS is updated.

## 🛡️ Safety Features

### Backup Verification
- **Checksums:** SHA256 verification for all archives
- **Size Validation:** Ensures complete data transfer
- **Service Health:** Validates all services start correctly

### Rollback Options
- Original server remains untouched until verification
- Complete backup logs for troubleshooting
- Individual service restart capabilities

### Data Integrity
- PostgreSQL dumps with full consistency
- Volume-level backups preserve file permissions
- Service-specific exports (n8n credentials, etc.)

## 🆘 Troubleshooting

### Common Issues

#### Services Not Starting
```bash
# Check specific service logs
docker logs <service-name>

# Restart individual service
docker compose restart <service-name>

# Full restart
make restart
```

#### Database Connection Issues
```bash
# Check PostgreSQL status
docker exec postgres pg_isready -U postgres

# View database logs
docker logs postgres

# Restart database
docker compose -f docker-compose.supabase.yml restart db
```

#### Volume Mount Issues
```bash
# List volumes
docker volume ls | grep local-package

# Inspect volume
docker volume inspect <volume-name>

# Recreate if needed
docker volume rm <volume-name>
docker volume create <volume-name>
```

### Getting Help
1. **Check logs:** `~/ai-stack/migration_restore_*.log`
2. **Service status:** `make status`
3. **Health checks:** `make test`
4. **Migration summary:** `~/ai-stack/MIGRATION_COMPLETE.md`

## 📈 Performance Optimization

### Resource Requirements
- **RAM:** 8GB+ recommended (4GB minimum)
- **Storage:** 50GB+ for full stack with models
- **CPU:** 4+ cores recommended
- **Network:** Stable connection for model downloads

### Optimization Tips
```bash
# Monitor resource usage
htop
docker stats

# Optimize Docker
docker system prune -f

# Check disk usage
df -h
du -sh ~/ai-stack
```

## 🔒 Security Checklist

### Post-Migration Security
- [ ] Change default passwords
- [ ] Update API keys in `.env`
- [ ] Review firewall settings
- [ ] Verify SSL certificates
- [ ] Test authentication flows
- [ ] Update backup schedules

### Network Security
- [ ] Configure firewall rules
- [ ] Set up fail2ban (optional)
- [ ] Enable automatic security updates
- [ ] Monitor access logs

---

## 🎯 Quick Commands Reference

### Source Machine
```bash
# Create backup
./scripts/source-machine-backup.sh

# Transfer to target
cd ~/ai-stack-migration/transfer
./transfer-to-target.sh user target-host
```

### Target Machine
```bash
# Setup and restore
sudo ./target-machine-setup.sh

# Manage services
cd ~/ai-stack
make status|logs|restart|test
```

### Verification
```bash
# Check all services
curl http://localhost:3000  # Open WebUI
curl http://localhost:5678  # n8n
curl http://localhost:3001  # Flowise
curl http://localhost:3003  # Metabase
curl http://localhost:6333  # Qdrant
```

**Migration complete! Your AI stack is now running on Infomaniak! 🚀**
