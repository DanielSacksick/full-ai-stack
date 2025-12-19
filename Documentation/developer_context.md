# Developer Context - Local AI Stack

## Project Overview

This is a **self-hosted, sovereign AI infrastructure** combining vector databases, language models, and automation tools. The project creates a comprehensive "master RAG" / "ultimate assistant" with access to internal and external data for business process automation.

### Architecture Philosophy
- **Containerized Services**: Docker Compose with profile-based deployment (CPU/GPU profiles)
- **Unified Access**: Caddy reverse proxy for single domain access
- **Modular Design**: Independent, containerized services with zero trust security
- **External Network**: All services communicate via `ai_services_network` external network

## Core Technology Stack

### **Data Layer**
- **PostgreSQL** (via Supabase): Primary database with extensions
- **Qdrant**: Vector database for embeddings and similarity search
- **Redis/Valkey**: Caching and session storage
- **Neo4j**: Graph database with SSL configuration

### **AI/ML Layer**
- **Ollama**: Local LLM hosting (CPU/GPU profiles)
- **Open WebUI**: Chat interface for LLMs
- **Flowise**: Visual AI workflow builder
- **Embedding Services**: Text embedding generation

### **Automation Layer**
- **n8n**: Workflow automation platform
- **Crawl4AI**: Web scraping and content extraction

### **Infrastructure Layer**
- **Caddy**: Reverse proxy with automatic HTTPS
- **Kong**: API gateway for Supabase services
- **Metabase**: Business intelligence and analytics
- **Keila**: Email marketing platform

### **Development Tools**
- **Scripts**: Utility and deployment automation
- **Health Checks**: Service validation and testing
- **Environment Management**: Automated .env generation and secret rotation

## Project Structure

```
local-package-v3-clean/
├── Documentation/           # Project documentation
├── services/              # Individual service implementations
│   ├── crawl4ai/         # Web scraping service (full clone)
│   ├── n8n/              # n8n workflows and backups
│   ├── ollama_cloud_proxy/ # OpenAI-compatible proxy
│   ├── searxng/          # Search engine configuration
│   └── website/          # Website service directory
├── setup/                # Database initialization scripts
├── volumes/              # Persistent data volumes
├── scripts/              # Utility and deployment scripts
│   ├── tests/            # Health checks and testing
│   ├── examples/         # Configuration examples
│   └── archive/          # Archived scripts
├── docker-compose.yml    # Main services configuration
├── docker-compose.supabase.yml # Supabase stack
├── Caddyfile            # Reverse proxy configuration
├── Makefile             # Build and deployment commands
└── kong.yml             # API gateway configuration
```

## Service Architecture

### Main Services (`docker-compose.yml`)

#### **Infrastructure Services**
- **caddy**: Reverse proxy (ports 80, 443)
- **redis**: Cache/session store (Valkey 8-alpine)
- **neo4j**: Graph database with SSL (ports 7474, 7687)

#### **AI Services**
- **ollama-cpu/gpu/gpu-amd**: LLM hosting (profiles: cpu, gpu-nvidia, gpu-amd)
- **open-webui**: Chat interface (port 3000→8080)
- **flowise**: Visual AI workflows (port 3001)
- **ollama-cloud-proxy**: OpenAI-compatible API proxy

#### **Data Services**
- **qdrant**: Vector database (port 6333)
- **searxng**: Search aggregation (port 8080)
- **crawl4ai**: Web scraping (port 11235)

#### **Automation Services**
- **n8n**: Workflow automation (port 5678)
- **n8n-import**: Credential/workflow import service

#### **Business Services**
- **metabase**: BI platform for analytics and dashboards (port 3003→3000)
- **keila**: Email marketing platform (port 4000)
- **ollama-cloud-proxy**: OpenAI-compatible API proxy (internal)

### Supabase Stack (`docker-compose.supabase.yml`)

#### **Core Services**
- **db**: PostgreSQL with extensions (port 5432)
- **kong**: API gateway (ports 8000, 8443)
- **auth**: Authentication service (GoTrue)
- **rest**: PostgREST API (port 8005→3000)

#### **Additional Services**
- **storage**: File storage API
- **realtime**: WebSocket subscriptions
- **functions**: Edge functions runtime
- **meta**: Database metadata API
- **imgproxy**: Image transformation
- **supavisor**: Connection pooler
- **supabase-studio**: Admin interface (port 3002→3000)
- **analytics**: Usage analytics service
- **vector**: Vector/embedding service

## Network Configuration

### External Network
All services use the external network `ai_services_network`:
```yaml
networks:
  internal:
    name: ai_services_network
    external: true
```

### Reverse Proxy Routes (Caddy)
- **N8N**: `{$N8N_HOSTNAME}` → n8n:5678
- **Open WebUI**: `{$WEBUI_HOSTNAME}` → open-webui:8080
- **Flowise**: `{$FLOWISE_HOSTNAME}` → flowise:3001
- **Supabase**: `{$SUPABASE_HOSTNAME}` → kong:8000
- **Qdrant**: `{$QDRANT_HOSTNAME}` → qdrant:6333
- **Neo4j**: `{$NEO4J_HOSTNAME}` → neo4j:7474
- **SearXNG**: `{$SEARXNG_HOSTNAME}` → searxng:8080
- **Metabase**: `{$METABASE_HOSTNAME}` → metabase:3000
- **Keila**: `{$KEILA_HOSTNAME}` → keila:4000
- **Crawl4AI**: `{$CRAWL4AI_HOSTNAME}` → crawl4ai:11235

## Environment Configuration

### Required Environment Variables
The project uses environment variables for configuration. Key variables include:

#### **Hostnames**
- `N8N_HOSTNAME`, `WEBUI_HOSTNAME`, `FLOWISE_HOSTNAME`
- `SUPABASE_HOSTNAME`, `APP_HOSTNAME`, `QDRANT_HOSTNAME`
- `NEO4J_HOSTNAME`, `METABASE_HOSTNAME`, `KEILA_HOSTNAME`

#### **Database**
- `POSTGRES_PASSWORD`, `POSTGRES_USER`, `POSTGRES_DB`
- `NEO4J_USERNAME`, `NEO4J_PASSWORD`

#### **Supabase**
- `ANON_KEY`, `SERVICE_ROLE_KEY`, `JWT_SECRET`
- `API_EXTERNAL_URL`, `GOTRUE_SITE_URL`

#### **Security**
- `KEILA_SECRET_KEY_BASE`
- `N8N_ENCRYPTION_KEY`, `N8N_USER_MANAGEMENT_JWT_SECRET`

## Build and Deployment

### Makefile Commands

#### **Core Operations**
- `make up`: Start the complete stack
- `make down`: Stop all services
- `make restart`: Restart all services
- `make status`: Show running containers

#### **Environment Management**
- `make env`: Generate/regenerate .env file
- `make refresh-env`: Complete environment refresh
- `make init`: Initialize application

#### **Service Management**
- `make crawl4ai-up`: Start Crawl4AI service
- `make proxy-up`: Start Ollama cloud proxy

#### **Maintenance**
- `make reset`: Complete cleanup (volumes, networks)
- `make clean`: Docker system cleanup
- `make test`: Run health checks
- `make logs`: View live logs

### Deployment Profiles

#### **CPU Profile** (Default)
```bash
docker compose --profile cpu up -d
```
- Uses `ollama-cpu` service
- Suitable for development and light workloads

#### **GPU Profiles**
```bash
# NVIDIA GPU
docker compose --profile gpu-nvidia up -d

# AMD GPU  
docker compose --profile gpu-amd up -d
```
- Uses hardware acceleration for LLM inference
- Requires proper GPU drivers and Docker GPU support

## Database Schema

### PostgreSQL Setup (`setup/` directory)
- **00-init_roles.sql**: Database roles and permissions
- **01-init_extensions.sql**: PostgreSQL extensions
- **03-init_functions.sql**: Custom database functions
- **04-init_permissions.sql**: Security permissions
- **99-set-passwords.sh**: Password configuration
- **initialize.py**: Application initialization script

### Key Extensions
- **pgvector**: Vector similarity search
- **uuid-ossp**: UUID generation
- **pg_stat_statements**: Query performance monitoring

## Security Configuration

### SSL/TLS
- **Caddy**: Automatic HTTPS with Let's Encrypt
- **Neo4j**: SSL certificates in `volumes/neo4j/certificates/`
- **Kong**: API gateway with authentication plugins

### Authentication
- **Supabase Auth**: JWT-based authentication
- **Kong Plugins**: key-auth, basic-auth, JWT validation
- **API Keys**: Separate anon and service role keys

### Network Security
- **Internal Network**: All services isolated
- **Reverse Proxy**: Single entry point via Caddy
- **CORS Configuration**: Properly configured for web access

## Development Workflow

### Initial Setup
1. **Environment**: Run `make env` to generate configuration
2. **Network**: Create external network: `docker network create ai_services_network`
3. **Initialize**: Run `make init` for database setup
4. **Start Stack**: Run `make up` to start all services
5. **Services**: Individual services can be started as needed

### Service Access
- **Supabase Studio**: http://localhost:3002
- **Open WebUI**: http://localhost:3000
- **n8n**: http://localhost:5678
- **Flowise**: http://localhost:3001
- **Crawl4AI**: http://localhost:11235

### Development Tips
- **Logs**: Use `make logs` for debugging
- **Health Checks**: Run `make test` for service validation
- **Database Access**: Direct PostgreSQL access on port 5432
- **Service Logs**: Individual service logs available via `docker logs <container>`


## Troubleshooting

### Common Issues

#### **Database Password Synchronization Issues**
- **Symptom**: Supabase services (e.g., `auth`, `rest`) fail to start or enter a restart loop after you have updated secrets in the `.env` file. Logs may show connection or authentication errors to the database.
- **Cause**: The PostgreSQL database preserves its data and user passwords in a persistent Docker volume (`postgres-data`). The initialization scripts that set passwords from your `.env` file only run the very first time this volume is created. If you update the passwords in `.env` later, the services will try to connect with the new passwords, but the database will still expect the old ones.
- **Solution**: Manually update the passwords in the running database without deleting your data.
  1.  Ensure the database container is running: `make start-db` or `docker compose up -d db`.
  2.  Execute the password update script inside the container: `docker exec --env-file .env postgres bash /docker-entrypoint-initdb.d/99-set-passwords.sh`.
  3.  Restart the full stack: `make up`.

#### **Service Dependencies**
- Ensure PostgreSQL is healthy before starting other services
- Check network connectivity between containers
- Verify environment variables are properly set

#### **Memory Requirements**
- **Ollama Models**: Require significant RAM (4-8GB+ for larger models)
- **Neo4j**: Configure heap size based on available memory
- **Docker Resources**: Ensure adequate Docker memory allocation

#### **SSL/Certificate Issues**
- **Neo4j SSL**: Certificates must exist in `volumes/neo4j/certificates/`
- **Caddy HTTPS**: Requires valid domain for Let's Encrypt
- **Development**: Use localhost addresses for local development

#### **Port Conflicts**
- Check for conflicting services on standard ports
- Modify port mappings in docker-compose files if needed
- Use `docker ps` to identify port usage

### Health Checks
The project includes comprehensive health checks in `scripts/tests/`:
- **Database**: PostgreSQL connection and schema validation
- **APIs**: HTTP endpoint availability via health check scripts
- **Services**: Container health status monitoring
- **Authentication**: JWT token validation
- **Crawl4AI**: Built-in health endpoint at `/health`

### Github Personal Access Tokns
Some apps require a github container registry. It takes a personal access token to access github repositories. You can generate one at https://github.com/settings/tokens/new.
If during the make up command all apps are trying to pull from openwebui, it is a typical indicator that you are logged out of github.

## Extension Points

### Adding New Services
1. **Add to docker-compose.yml**: Define service configuration
2. **Update Caddyfile**: Add reverse proxy route
3. **Environment Variables**: Add required configuration
4. **Network**: Ensure service joins `ai_services_network`

### Custom Agents
- **n8n Workflows**: Visual workflow automation with pre-built RAG agents
- **Flowise Flows**: AI-powered workflow creation
- **Crawl4AI Integration**: Advanced web scraping with LLM capabilities

### API Integration
- **Ollama Cloud Proxy**: OpenAI-compatible API for local models
- **Supabase APIs**: Full database and authentication APIs
- **Vector Search**: Qdrant integration for similarity search

## Production Considerations

### Performance
- **Database Tuning**: Optimize PostgreSQL configuration
- **Caching**: Leverage Redis for performance
- **CDN**: Consider CDN for static assets
- **Load Balancing**: Scale services horizontally

### Security
- **Environment Variables**: Use secure secret management
- **Network Isolation**: Implement proper network segmentation
- **Regular Updates**: Keep container images updated
- **Monitoring**: Implement comprehensive logging and monitoring

### Backup Strategy
- **Database Backups**: Regular PostgreSQL dumps
- **Volume Backups**: Persistent data volumes
- **Configuration**: Version control all configuration files
- **Disaster Recovery**: Document recovery procedures

## Contributing

### Code Organization
- **Services**: Each service in separate directory
- **Configuration**: Centralized in root directory
- **Documentation**: Comprehensive documentation in `Documentation/`
- **Testing**: Health checks and validation scripts

### Development Standards
- **Docker**: All services containerized
- **Environment**: Configuration via environment variables
- **Networking**: Use internal Docker networks
- **Logging**: Structured logging with appropriate levels

This documentation provides the complete context needed for any developer or AI agent to understand, maintain, and extend this local AI infrastructure stack.
