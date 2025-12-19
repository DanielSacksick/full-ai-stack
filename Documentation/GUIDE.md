# Local AI Stack - Installation Guide

## Prerequisites

- Linux/Unix-based system (Ubuntu/Debian recommended)
- Python 3.8+
- Git
- 8GB RAM minimum (16GB recommended)
- 20GB free disk space
- (Optional) NVIDIA GPU with CUDA support

Note: Docker, Docker Compose, Make, and Caddy will be automatically installed by our setup script.

## Quick Start

1. **Clone the Repository**
   ```bash
   git clone <repository-url>
   cd local-package-v2
   ```

2. **Run the Installation Script**
   ```bash
   # Make the script executable
   chmod +x install.sh
   
   # Run the installation script
   ./install.sh
   ```
   This script will install:
   - Docker Engine
   - Docker Compose plugin
   - Make
   - Caddy server
   
   Note: After installation, you'll need to log out and back in for Docker permissions to take effect.

3. **Configure Environment**
   ```bash
   # Copy example environment file
   cp .env.example .env
   
   # Edit .env with your settings
   nano .env

   # Or generate env with bash
   chmod +x generate-env.sh
./generate-env.sh
   ```

   **Important**: When deploying to cloud/production, make sure to update the `SUPABASE_URL` in your `.env` file. The default value `http://localhost:8005` is only for local development.

4. **Configure Local DNS (Development)**
   You can use the helper script to set up local DNS:
   ```bash
   # Make the script executable
   chmod +x examples/setup-hosts.example.sh
   
   # Copy and customize if needed
   cp examples/setup-hosts.example.sh setup-hosts.sh
   
   # Run the script
   ./setup-hosts.sh
   ```
   This will add all necessary local domains to your `/etc/hosts` file:
   ```
   127.0.0.1 flowise.localhost
   127.0.0.1 n8n.localhost
   127.0.0.1 webui.localhost
   127.0.0.1 studio.localhost
   127.0.0.1 rest.localhost
   127.0.0.1 appflowy.localhost
   127.0.0.1 saas.localhost
   127.0.0.1 qdrant.localhost
   127.0.0.1 searx.localhost
   127.0.0.1 ollama.localhost
   ```

4. **Start the Stack**
   ```bash
   # Using make (recommended)
   make create    # First time setup
   # OR
   make up        # Regular startup

   # Without make
   python3 start_services.py --profile=cpu
   ```

## Available Commands

```bash
# Start services
make up

# Stop services
make down

# Full cleanup (volumes + network)
make hard-stop

# View logs
make logs

# Check status
make status

# Restart all services
make restart

# Reset SearXNG configuration
make reset-searxng
```

## Service Access

Default local endpoints:
- n8n: http://n8n.localhost
- Ollama Web UI: http://webui.localhost
- Flowise: http://flowise.localhost
- Ollama API: http://ollama.localhost
- Supabase Studio: http://studio.localhost
- Supabase REST: http://rest.localhost
- Supabase Meta: http://meta.localhost
- Qdrant: http://qdrant.localhost
- SearXNG: http://searx.localhost
- AppFlowy: http://appflowy.localhost


## Stack Components

1. **Infrastructure**
   - Caddy (Reverse Proxy)
   - Docker Network (internal, automatically created)
   - Volume Management
   - Automatic service discovery and routing

2. **Data Layer**
   - Supabase (PostgreSQL + Auth + Meta)
   - Qdrant (Vector Database)
   - Redis (Caching)

3. **AI & Processing**
   - Ollama (Local LLMs)
   - Flowise (AI Workflows)
   - Custom Agents

4. **Tools & Interfaces**
   - n8n (Automation)
   - AppFlowy (Document Management)
   - SearXNG (Search)


## Profiles

- `cpu`: Standard profile for CPU-only operation (default)
- `gpu-nvidia`: NVIDIA GPU support for Ollama services
- `gpu-amd`: AMD GPU support for Ollama services (if available)

Profiles can be selected using:
```bash
# Using make
make create PROFILE=gpu-nvidia

# Using Python script directly
python3 start_services.py --profile=gpu-nvidia
```

Note: Ollama services are only included in GPU profiles (gpu-nvidia, gpu-amd) and not in the CPU profile.

## Supabase Setup

The Supabase stack consists of three main components:

1. **PostgreSQL Database** (container: postgres)
   - Core database service with extensions for auth and JSON support
   - Automatically initialized with roles, schemas, and permissions

2. **PostgREST API** (container: supabase-rest)
   - RESTful API interface for the PostgreSQL database
   - Exposes the public schema by default

3. **Postgres Meta** (container: supabase-meta)
   - Metadata service required for Supabase Studio to function properly
   - Enables schema visualization and table management

4. **Supabase Studio** (container: supabase-studio)
   - Web-based admin interface for database management
   - Requires the Meta service to display schemas and create tables

If you experience issues with Supabase Studio (cannot see schemas or create tables), ensure that all three services are running properly:

```bash
docker ps | grep supabase
```

## Troubleshooting

1. **Services Won't Start**
   ```bash
   make hard-stop
   make create
   ```

2. **Network Issues**
   ```bash
   # Recreate network
   docker network rm internal
   make up
   ```

3. **Permission Issues**
   ```bash
   # Fix volume permissions
   sudo chown -R $USER:$USER volumes/
   ```

4. **Reset Configuration**
   ```bash
   make hard-stop
   rm -rf volumes/*
   make create
   ```

## Security Notes

- All services are protected behind Caddy reverse proxy
- Local LLMs ensure data privacy
- Environment variables for sensitive configuration
- Default credentials should be changed in production

## Production Deployment

1. Update `.env` with production values
2. Configure SSL in Caddy
3. Update security settings
4. Use proper DNS instead of /etc/hosts
5. Configure backup strategy

## Maintenance

- Regular updates: `docker-compose pull`
- Backup volumes directory
- Monitor logs: `make logs`
- Check service health: `make status`
