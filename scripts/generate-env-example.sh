#!/bin/bash
set -euo pipefail

# Colors
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${BLUE}🔧 Generating .env.example${NC}"
echo "========================================"

# Check if .env exists
if [ ! -f ".env" ]; then
    echo -e "${YELLOW}⚠️  .env file not found. Creating template from scratch.${NC}"
    CREATE_FROM_SCRATCH=true
else
    CREATE_FROM_SCRATCH=false
fi

# Create .env.example
cat > .env.example << 'EOF'
# ============================================
# AI SERVICES STACK - ENVIRONMENT VARIABLES
# ============================================
# 
# SECURITY WARNING: Never commit real secrets to git!
# Copy this file to .env and fill in your actual values.
#
# Usage:
#   cp .env.example .env
#   nano .env  # Edit with your values
#

# ============================================
# DATABASE CONFIGURATION
# ============================================

# PostgreSQL (Supabase)
POSTGRES_USER=postgres
POSTGRES_PASSWORD=CHANGEME_STRONG_PASSWORD_HERE
POSTGRES_DB=postgres
POSTGRES_HOST=db
POSTGRES_PORT=5432

# Supabase Database Password
SUPABASE_DB_PASSWORD=CHANGEME_STRONG_PASSWORD_HERE

# Supabase Auth Admin Password
SUPABASE_AUTH_ADMIN_DB_PASSWORD=CHANGEME_STRONG_PASSWORD_HERE

# ============================================
# SUPABASE SECRETS
# ============================================
# Generate with: openssl rand -base64 32

# JWT Secret (used for signing tokens)
JWT_SECRET=CHANGEME_GENERATE_WITH_OPENSSL_RAND_BASE64_32

# Anonymous Key (public, safe to expose in frontend)
ANON_KEY=CHANGEME_GENERATE_JWT_WITH_SUPABASE_CLI

# Service Role Key (secret, server-side only)
SERVICE_ROLE_KEY=CHANGEME_GENERATE_JWT_WITH_SUPABASE_CLI

# Secret Key Base (for session encryption)
SECRET_KEY_BASE=CHANGEME_GENERATE_WITH_OPENSSL_RAND_BASE64_32

# Vault Encryption Key
VAULT_ENC_KEY=CHANGEME_GENERATE_WITH_OPENSSL_RAND_BASE64_32

# JWT Expiry (in seconds)
JWT_EXPIRY=3600

# ============================================
# N8N CONFIGURATION
# ============================================

# N8N Encryption Keys (generate with: openssl rand -hex 32)
N8N_ENCRYPTION_KEY=CHANGEME_GENERATE_WITH_OPENSSL_RAND_HEX_32
N8N_USER_MANAGEMENT_JWT_SECRET=CHANGEME_GENERATE_WITH_OPENSSL_RAND_HEX_32

# N8N Hostname (use domain or :port for local)
N8N_HOSTNAME=:8001
N8N_PROTOCOL=https

# ============================================
# AI API KEYS
# ============================================

# OpenAI API Key (get from: https://platform.openai.com/api-keys)
OPENAI_API_KEY=sk-CHANGEME_YOUR_OPENAI_KEY_HERE

# Anthropic API Key (optional, for Claude)
# ANTHROPIC_API_KEY=sk-ant-CHANGEME

# ============================================
# SERVICE HOSTNAMES
# ============================================
# Use domain names for production or :port for local development

WEBUI_HOSTNAME=:8002
OLLAMA_HOSTNAME=:8004
SUPABASE_HOSTNAME=:8005
SEARXNG_HOSTNAME=:8006
APP_HOSTNAME=:8007
QDRANT_HOSTNAME=:8008
NEO4J_HOSTNAME=:7474
ODOO_HOSTNAME=:8069
METABASE_HOSTNAME=:3003
COPILOT_HOSTNAME=:8007

# ============================================
# QDRANT CONFIGURATION
# ============================================

# Qdrant API Key (optional, for authentication)
QDRANT_API_KEY=

# ============================================
# ODOO CONFIGURATION
# ============================================

ODOO_DB_USER=odoo
ODOO_DB_PASSWORD=CHANGEME_ODOO_PASSWORD_HERE
ODOO_DB_NAME=odoo

# ============================================
# METABASE CONFIGURATION
# ============================================

METABASE_SITE_NAME=AI Stack Analytics

# SMTP Configuration (optional, for email notifications)
METABASE_SMTP_HOST=
METABASE_SMTP_PORT=587
METABASE_SMTP_USER=
METABASE_SMTP_PASS=
METABASE_SMTP_FROM=

# ============================================
# SUPABASE AUTH CONFIGURATION
# ============================================

# External URL for API
API_EXTERNAL_URL=http://localhost:8000

# GoTrue Site URL (where your frontend is hosted)
GOTRUE_SITE_URL=http://localhost:3000

# Allowed redirect URLs (comma-separated)
GOTRUE_URI_ALLOW_LIST=http://localhost:3000/*,http://localhost:8000/*

# Disable public signups (true/false)
GOTRUE_DISABLE_SIGNUP=false

# Enable anonymous users
ENABLE_ANONYMOUS_USERS=false

# Enable phone signup
ENABLE_PHONE_SIGNUP=false
ENABLE_PHONE_AUTOCONFIRM=false

# ============================================
# SMTP CONFIGURATION (for auth emails)
# ============================================

SMTP_HOST=smtp.example.com
SMTP_PORT=587
SMTP_USER=your-email@example.com
SMTP_PASS=CHANGEME_SMTP_PASSWORD
SMTP_SENDER_NAME=AI Services Stack

# ============================================
# KONG API GATEWAY
# ============================================

KONG_HTTP_PORT=8000
KONG_HTTPS_PORT=8443

# Dashboard credentials
DASHBOARD_USERNAME=admin
DASHBOARD_PASSWORD=CHANGEME_DASHBOARD_PASSWORD

# CORS origins (comma-separated)
SUPABASE_CORS_EXTRA_ORIGINS=http://localhost:3000

# ============================================
# SUPABASE POOLER
# ============================================

POOLER_TENANT_ID=pooler-dev
POOLER_DEFAULT_POOL_SIZE=20
POOLER_MAX_CLIENT_CONN=100
POOLER_PROXY_PORT_TRANSACTION=6543

# ============================================
# IMAGE PROXY
# ============================================

IMGPROXY_ENABLE_WEBP_DETECTION=true

# ============================================
# EDGE FUNCTIONS
# ============================================

FUNCTIONS_VERIFY_JWT=false

# ============================================
# SEARXNG CONFIGURATION
# ============================================

SEARXNG_UWSGI_WORKERS=4
SEARXNG_UWSGI_THREADS=4

# ============================================
# SSL/TLS CONFIGURATION
# ============================================

# Let's Encrypt email (for production with real domains)
LETSENCRYPT_EMAIL=internal

# ============================================
# TIMEZONE
# ============================================

TZ=UTC

# ============================================
# NOTES
# ============================================
#
# Security Best Practices:
# 1. Use strong, unique passwords for each service
# 2. Generate cryptographic keys with openssl
# 3. Never commit .env to git (it's in .gitignore)
# 4. Rotate secrets regularly in production
# 5. Use environment-specific .env files (.env.prod, .env.dev)
#
# Generate secure random strings:
#   openssl rand -base64 32  # For passwords/secrets
#   openssl rand -hex 32     # For hex keys
#
# Generate Supabase JWT tokens:
#   Use Supabase CLI or https://supabase.com/docs/guides/self-hosting
#
EOF

echo -e "${GREEN}✅ .env.example created successfully!${NC}"
echo ""
echo "Next steps:"
echo "1. Copy to .env:     cp .env.example .env"
echo "2. Edit .env:        nano .env"
echo "3. Generate secrets: openssl rand -base64 32"
echo "4. Never commit .env to git!"
echo ""

# If .env doesn't exist, offer to create it
if [ "$CREATE_FROM_SCRATCH" = true ]; then
    read -p "Create .env from .env.example now? (y/N) " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        cp .env.example .env
        echo -e "${GREEN}✅ .env created. Edit it with your actual values.${NC}"
    fi
fi
