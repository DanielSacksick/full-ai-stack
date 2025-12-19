#!/bin/bash
set -e

# Complete .env Generation Script
# Generates all secrets and creates production-ready .env file

echo "🔧 Starting complete .env generation..."

# Check if .env already exists
if [ -f ".env" ]; then
    echo "⚠️  .env file already exists!"
    read -p "Do you want to overwrite it? (y/N): " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        echo "❌ Aborted. Existing .env preserved."
        exit 1
    fi
    # Backup existing .env
    BACKUP_FILE=".env.backup.$(date +%Y%m%d_%H%M%S)"
    cp .env "$BACKUP_FILE"
    echo "✅ Backup created: $BACKUP_FILE"
fi

# Copy template
cp scripts/examples/.env.example .env
echo "✅ Template copied to .env"

# Generate secure secrets
echo "🔑 Generating secure secrets..."

# JWT Secret (32 bytes hex)
JWT_SECRET=$(openssl rand -hex 32)

# PostgreSQL passwords
POSTGRES_PASSWORD=$(openssl rand -base64 24 | tr -d '=+/' | cut -c1-20)
AUTHENTICATOR_PASSWORD=$(openssl rand -base64 24 | tr -d '=+/' | cut -c1-20)
SUPABASE_AUTH_ADMIN_DB_PASSWORD=$(openssl rand -base64 24 | tr -d '=+/' | cut -c1-20)
SUPABASE_DB_PASSWORD=$(openssl rand -base64 24 | tr -d '=+/' | cut -c1-20)
SUPABASE_STORAGE_ADMIN_PASSWORD=$(openssl rand -base64 24 | tr -d '=+/' | cut -c1-20)

# Dashboard & Admin passwords
DASHBOARD_PASSWORD=$(openssl rand -base64 16 | tr -d '=+/' | cut -c1-12)
GOTRUE_ADMIN_PASSWORD=$(openssl rand -base64 16 | tr -d '=+/' | cut -c1-12)
SUPERSET_ADMIN_PASSWORD=$(openssl rand -base64 16 | tr -d '=+/' | cut -c1-12)
ODOO_ADMIN_PASSWORD=$(openssl rand -base64 16 | tr -d '=+/' | cut -c1-12)
ODOO_DB_PASSWORD=$(openssl rand -base64 24 | tr -d '=+/' | cut -c1-20)
NEO4J_PASSWORD=$(openssl rand -base64 16 | tr -d '=+/' | cut -c1-12)
QDRANT_DASHBOARD_PASSWORD=$(openssl rand -base64 16 | tr -d '=+/' | cut -c1-12)

# Service keys
URL_SIGNER_SECRET=$(openssl rand -hex 32)
SECRET_KEY_BASE=$(openssl rand -hex 64)
VAULT_ENC_KEY=$(openssl rand -hex 32)
N8N_ENCRYPTION_KEY=$(openssl rand -hex 32)
N8N_JWT_SECRET=$(openssl rand -hex 32)
SUPERSET_SECRET_KEY=$(openssl rand -hex 32)
KEILA_SECRET_KEY_BASE=$(openssl rand -hex 64)
QDRANT_API_KEY=$(openssl rand -base64 32 | tr -d '=+/')

echo "✅ Basic secrets generated"

# Generate coherent Supabase JWTs
echo "🔑 Generating coherent Supabase JWTs..."

# Create temporary JWT generation script
cat > /tmp/generate_supabase_jwts.js << 'EOF'
const crypto = require('crypto');

function base64url(str) {
  return Buffer.from(str)
    .toString('base64')
    .replace(/\+/g, '-')
    .replace(/\//g, '_')
    .replace(/=/g, '');
}

function generateJWT(secret, payload) {
  const header = { alg: 'HS256', typ: 'JWT' };
  
  const encodedHeader = base64url(JSON.stringify(header));
  const encodedPayload = base64url(JSON.stringify(payload));
  
  const signature = crypto
    .createHmac('sha256', secret)
    .update(`${encodedHeader}.${encodedPayload}`)
    .digest();
  
  const encodedSignature = base64url(signature);
  
  return `${encodedHeader}.${encodedPayload}.${encodedSignature}`;
}

const secret = process.argv[2];
const iat = Math.floor(Date.now() / 1000);
const exp = iat + (10 * 365 * 24 * 60 * 60); // 10 years

const anonPayload = {
  iss: 'supabase',
  role: 'anon',
  iat: iat,
  exp: exp
};

const serviceRolePayload = {
  iss: 'supabase', 
  role: 'service_role',
  iat: iat,
  exp: exp
};

const serviceAdminPayload = {
  iss: 'supabase',
  role: 'service_admin',
  iat: iat,
  exp: exp
};

console.log('ANON_KEY=' + generateJWT(secret, anonPayload));
console.log('SERVICE_ROLE_KEY=' + generateJWT(secret, serviceRolePayload));
console.log('SERVICE_ADMIN_ROLE_KEY=' + generateJWT(secret, serviceAdminPayload));
EOF

# Generate coherent JWTs
JWT_OUTPUT=$(node /tmp/generate_supabase_jwts.js "$JWT_SECRET")
ANON_KEY=$(echo "$JWT_OUTPUT" | grep "ANON_KEY=" | cut -d'=' -f2)
SERVICE_ROLE_KEY=$(echo "$JWT_OUTPUT" | grep "SERVICE_ROLE_KEY=" | cut -d'=' -f2)
SERVICE_ADMIN_ROLE_KEY=$(echo "$JWT_OUTPUT" | grep "SERVICE_ADMIN_ROLE_KEY=" | cut -d'=' -f2)

# Clean up temp file
rm /tmp/generate_supabase_jwts.js

echo "✅ Coherent JWTs generated"

# Update .env file with all generated secrets
echo "📝 Updating .env with generated secrets..."

# PostgreSQL & Database
sed -i "s/POSTGRES_PASSWORD=.*/POSTGRES_PASSWORD=$POSTGRES_PASSWORD/" .env
sed -i "s/AUTHENTICATOR_PASSWORD=.*/AUTHENTICATOR_PASSWORD=$AUTHENTICATOR_PASSWORD/" .env
sed -i "s/SUPABASE_AUTH_ADMIN_DB_PASSWORD=.*/SUPABASE_AUTH_ADMIN_DB_PASSWORD=$SUPABASE_AUTH_ADMIN_DB_PASSWORD/" .env
sed -i "s/SUPABASE_DB_PASSWORD=.*/SUPABASE_DB_PASSWORD=$SUPABASE_DB_PASSWORD/" .env
sed -i "s/SUPABASE_STORAGE_ADMIN_PASSWORD=.*/SUPABASE_STORAGE_ADMIN_PASSWORD=$SUPABASE_STORAGE_ADMIN_PASSWORD/" .env

# JWT & Supabase Keys
sed -i "s/JWT_SECRET=.*/JWT_SECRET=$JWT_SECRET/" .env
sed -i "s/SERVICE_ROLE_KEY=.*/SERVICE_ROLE_KEY=$SERVICE_ROLE_KEY/" .env
sed -i "s/ANON_KEY=.*/ANON_KEY=$ANON_KEY/" .env
sed -i "s/SERVICE_ADMIN_ROLE_KEY=.*/SERVICE_ADMIN_ROLE_KEY=$SERVICE_ADMIN_ROLE_KEY/" .env
sed -i "s/URL_SIGNER_SECRET=.*/URL_SIGNER_SECRET=$URL_SIGNER_SECRET/" .env

# Supabase Database Passwords
sed -i "s/AUTHENTICATOR_PASSWORD=.*/AUTHENTICATOR_PASSWORD=$AUTHENTICATOR_PASSWORD/" .env
sed -i "s/SUPABASE_AUTH_ADMIN_DB_PASSWORD=.*/SUPABASE_AUTH_ADMIN_DB_PASSWORD=$SUPABASE_AUTH_ADMIN_DB_PASSWORD/" .env
sed -i "s/SUPABASE_DB_PASSWORD=.*/SUPABASE_DB_PASSWORD=$SUPABASE_DB_PASSWORD/" .env
sed -i "s/SUPABASE_STORAGE_ADMIN_PASSWORD=.*/SUPABASE_STORAGE_ADMIN_PASSWORD=$SUPABASE_STORAGE_ADMIN_PASSWORD/" .env

# Dashboard & Admin Passwords
sed -i "s/DASHBOARD_PASSWORD=.*/DASHBOARD_PASSWORD=$DASHBOARD_PASSWORD/" .env
sed -i "s/GOTRUE_ADMIN_PASSWORD=.*/GOTRUE_ADMIN_PASSWORD=$GOTRUE_ADMIN_PASSWORD/" .env
sed -i "s/SUPERSET_ADMIN_PASSWORD=.*/SUPERSET_ADMIN_PASSWORD=$SUPERSET_ADMIN_PASSWORD/" .env
sed -i "s/ODOO_ADMIN_PASSWORD=.*/ODOO_ADMIN_PASSWORD=$ODOO_ADMIN_PASSWORD/" .env
sed -i "s/ODOO_DB_PASSWORD=.*/ODOO_DB_PASSWORD=$ODOO_DB_PASSWORD/" .env
sed -i "s/NEO4J_PASSWORD=.*/NEO4J_PASSWORD=$NEO4J_PASSWORD/" .env
sed -i "s/QDRANT_API_KEY=.*/QDRANT_API_KEY=$QDRANT_API_KEY/" .env
sed -i "s/QDRANT_DASHBOARD_PASSWORD=.*/QDRANT_DASHBOARD_PASSWORD=$QDRANT_DASHBOARD_PASSWORD/" .env

# Service Keys
sed -i "s/SECRET_KEY_BASE=.*/SECRET_KEY_BASE=$SECRET_KEY_BASE/" .env
sed -i "s/VAULT_ENC_KEY=.*/VAULT_ENC_KEY=$VAULT_ENC_KEY/" .env
sed -i "s/N8N_ENCRYPTION_KEY=.*/N8N_ENCRYPTION_KEY=$N8N_ENCRYPTION_KEY/" .env
sed -i "s/N8N_USER_MANAGEMENT_JWT_SECRET=.*/N8N_USER_MANAGEMENT_JWT_SECRET=$N8N_JWT_SECRET/" .env
sed -i "s/SUPERSET_SECRET_KEY=.*/SUPERSET_SECRET_KEY=$SUPERSET_SECRET_KEY/" .env
sed -i "s/KEILA_SECRET_KEY_BASE=.*/KEILA_SECRET_KEY_BASE=$KEILA_SECRET_KEY_BASE/" .env

echo "✅ All secrets updated in .env"

# Display summary
echo ""
echo "🎉 Complete .env file generated successfully!"
echo ""
echo "📋 Generated secrets summary:"
echo "  🔐 PostgreSQL passwords: 5 unique passwords"
echo "  🔑 JWT_SECRET: $JWT_SECRET"
echo "  🎫 ANON_KEY: Generated (coherent with JWT_SECRET)"
echo "  🎫 SERVICE_ROLE_KEY: Generated (coherent with JWT_SECRET)"
echo "  🎫 SERVICE_ADMIN_ROLE_KEY: Generated (coherent with JWT_SECRET)"
echo "  👤 Dashboard passwords: 6 unique passwords"
echo "  🔧 Service keys: 6 unique encryption keys"
echo ""
echo "⚠️  IMPORTANT NEXT STEPS:"
echo "  1. Review and customize domain names in .env"
echo "  2. Add your API keys (OpenAI, Anthropic, etc.)"
echo "  3. Configure SMTP settings for email"
echo "  4. Update any service-specific configurations"
echo ""
echo "🔒 Security notes:"
echo "  - All passwords are 12-20 characters with high entropy"
echo "  - JWT keys are cryptographically coherent"
echo "  - Secrets use secure random generation (OpenSSL)"
echo "  - .env file should NEVER be committed to git"
echo ""
echo "✅ Your stack is ready for secure deployment!"
