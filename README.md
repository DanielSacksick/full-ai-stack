# 🚀 AI Services Stack

A comprehensive, production-ready AI development stack built with Docker Compose. Deploy a complete AI infrastructure with workflow automation, vector databases, analytics, and more in minutes.

## ✨ Features

- **🔄 N8N** - Workflow automation and integration platform
- **🗄️ Supabase** - Complete backend (PostgreSQL + Auth + Storage + Realtime)
- **🤖 Ollama & OpenAI** - Local and cloud LLM integration
- **💬 Open WebUI** - Beautiful chat interface for LLMs
- **📊 Metabase** - Business intelligence and analytics
- **🏢 Odoo ERP** - Complete business management suite
- **🔍 Qdrant** - Vector database for semantic search
- **🧠 Graphiti + Neo4j** - Knowledge graph for temporal and entity-based reasoning
- **🛠️ Archon** - Agile coding management and project organization
- **🕷️ Crawl4AI** - Advanced web scraping and content extraction
- **🌐 SearXNG** - Privacy-respecting metasearch engine
- **🔐 Caddy** - Automatic HTTPS reverse proxy

## 🎯 Quick Start

### Prerequisites

- Docker Desktop or Docker Engine (20.10+)
- Docker Compose (2.0+)
- 8GB RAM minimum (16GB recommended)
- 50GB free disk space

### Installation

1. **Clone the repository**
   ```bash
   git clone https://github.com/yourusername/ai-services-stack.git
   cd ai-services-stack
   ```

2. **Create environment file**
   ```bash
   cp .env.example .env
   nano .env  # Edit with your values
   ```

3. **Generate secrets**
   ```bash
   # Generate strong passwords and keys
   openssl rand -base64 32  # For passwords/secrets
   openssl rand -hex 32     # For hex keys (N8N)
   ```

4. **Start the stack**
   ```bash
   # Create Docker network
   docker network create ai_services_network
   
   # Start Supabase services
   docker compose -f docker-compose.supabase.yml up -d
   
   # Start main services
   docker compose up -d
   ```

5. **Access services**
   - N8N: http://localhost:8001
   - Open WebUI: http://localhost:8002
   - Supabase Studio: http://localhost:3002
   - Metabase: http://localhost:3003
   - Odoo: http://localhost:8069

## 📋 Environment Variables

Key variables to configure in `.env`:

```bash
# Database
POSTGRES_PASSWORD=your_strong_password

# Supabase
JWT_SECRET=generate_with_openssl_rand_base64_32
ANON_KEY=generate_jwt_with_supabase_cli
SERVICE_ROLE_KEY=generate_jwt_with_supabase_cli

# N8N
N8N_ENCRYPTION_KEY=generate_with_openssl_rand_hex_32
N8N_USER_MANAGEMENT_JWT_SECRET=generate_with_openssl_rand_hex_32

# AI APIs
OPENAI_API_KEY=sk-your_openai_key_here

# Odoo
ODOO_DB_PASSWORD=your_odoo_password
```

See `.env.example` for complete configuration options.

## 🏗️ Architecture

```
┌─────────────┐
│    Caddy    │  Reverse Proxy (Auto HTTPS)
└──────┬──────┘
       │
       ├─────► N8N (Workflows)
       ├─────► Open WebUI (Chat Interface)
       ├─────► Supabase (Backend)
       ├─────► Metabase (Analytics)
       ├─────► Odoo (ERP)
       ├─────► Graphiti + Neo4j (Knowledge Graph)
       ├─────► Archon (Project Management)
       ├─────► Crawl4AI (Web Scraping)
       └─────► SearXNG (Search)
```

### Services Overview

| Service | Port | Purpose |
|---------|------|---------|
| Caddy | 80, 443 | Reverse proxy with auto HTTPS |
| N8N | 8001 | Workflow automation |
| Open WebUI | 8002 | LLM chat interface |
| Supabase Studio | 3002 | Database admin UI |
| Metabase | 3003 | Business intelligence |
| Ollama | 8004 | Local LLM runtime |
| Supabase API | 8005 | Backend API |
| SearXNG | 8006 | Privacy search |
| Qdrant | 8008 | Vector database |
| Neo4j | 7474, 7687 | Graph database (Bolt & HTTP) |
| Odoo | 8069 | ERP system |
| PostgreSQL | 5432 | Main database |
| Archon | - | Agile coding management (internal) |
| Crawl4AI | 11235 | Web scraping service |

## 🔧 Configuration

### GPU Support

For GPU acceleration with Ollama:

```bash
# NVIDIA GPU
docker compose --profile gpu-nvidia up -d

# AMD GPU
docker compose --profile gpu-amd up -d

# CPU only (default)
docker compose --profile cpu up -d
```

### Production Deployment

For production use:

1. **Use real domain names** in `.env`:
   ```bash
   N8N_HOSTNAME=n8n.yourdomain.com
   METABASE_HOSTNAME=metabase.yourdomain.com
   ```

2. **Set Let's Encrypt email**:
   ```bash
   LETSENCRYPT_EMAIL=admin@yourdomain.com
   ```

3. **Secure admin interfaces** - Bind to localhost only:
   ```yaml
   ports:
     - "127.0.0.1:3002:3000"  # Supabase Studio
     - "127.0.0.1:5432:5432"  # PostgreSQL
   ```

4. **Enable monitoring and backups**

## 🛠️ Management

### Start/Stop Services

```bash
# Start all services
docker compose up -d

# Stop all services
docker compose down

# View logs
docker compose logs -f [service_name]

# Restart a service
docker compose restart [service_name]
```

### Backup & Restore

```bash
# Backup database
docker exec postgres pg_dump -U postgres postgres > backup.sql

# Restore database
docker exec -i postgres psql -U postgres postgres < backup.sql
```

### Reset Everything

```bash
# Stop and remove all containers, volumes, networks
docker compose down -v
docker compose -f docker-compose.supabase.yml down -v

# Remove network
docker network rm ai_services_network

# Start fresh
docker network create ai_services_network
docker compose -f docker-compose.supabase.yml up -d
docker compose up -d
```

## 🔒 Security

### Important Security Considerations

⚠️ **Never expose admin interfaces to the internet without authentication:**
- Supabase Studio (port 3002)
- PostgreSQL (port 5432)
- Postgres Meta (port 8006)

⚠️ **Always use strong, unique passwords** for each service

⚠️ **Rotate secrets regularly** in production

⚠️ **Use HTTPS in production** (Caddy handles this automatically with real domains)

See [SECURITY.md](SECURITY.md) for comprehensive security guidelines.

## 📚 Documentation

- [Security Policy](SECURITY.md) - Security best practices
- [Public Release Checklist](PUBLIC_RELEASE_CHECKLIST.md) - For contributors
- [Documentation/](Documentation/) - Detailed guides and tutorials

## 🐛 Troubleshooting

### Common Issues

**Services won't start**
```bash
# Check logs
docker compose logs [service_name]

# Verify network exists
docker network ls | grep ai_services_network

# Check ports aren't in use
netstat -tuln | grep -E ':(5432|8001|8002|3002)'
```

**Database connection errors**
```bash
# Verify PostgreSQL is running
docker compose ps postgres

# Check database logs
docker compose logs postgres

# Verify credentials in .env
```

**Out of memory**
```bash
# Check Docker resources
docker stats

# Increase Docker Desktop memory allocation
# Settings → Resources → Memory (16GB recommended)
```

## 🤝 Contributing

Contributions are welcome! Please:

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Submit a pull request

## 📄 License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## 🙏 Acknowledgments

Built with amazing open-source projects:
- [Supabase](https://supabase.com/)
- [N8N](https://n8n.io/)
- [Ollama](https://ollama.ai/)
- [Open WebUI](https://github.com/open-webui/open-webui)
- [Metabase](https://www.metabase.com/)
- [Odoo](https://www.odoo.com/)
- [Qdrant](https://qdrant.tech/)
- [Caddy](https://caddyserver.com/)

## 📞 Support

- 📖 [Documentation](Documentation/)
- 🐛 [Issue Tracker](https://github.com/yourusername/ai-services-stack/issues)
- 💬 [Discussions](https://github.com/yourusername/ai-services-stack/discussions)

## ⭐ Star History

If you find this project useful, please consider giving it a star!

---

**Made with ❤️ for the AI community**
