#!/bin/bash
set -e

# Supabase Secrets Rotation Script
# Respects JWT coherence requirements

echo "🔄 Starting Supabase secrets rotation..."

# Backup current .env
BACKUP_FILE=".env.backup.$(date +%Y%m%d_%H%M%S)"
cp .env "$BACKUP_FILE"
echo "✅ Backup created: $BACKUP_FILE"

# Generate new JWT secret (32 bytes hex)
NEW_JWT_SECRET=$(openssl rand -hex 32)
echo "✅ New JWT_SECRET generated"

# Generate new JWTs with the new secret
# These must be coherent with the JWT_SECRET
echo "🔑 Generating coherent ANON_KEY and SERVICE_ROLE_KEY..."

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

console.log('ANON_KEY=' + generateJWT(secret, anonPayload));
console.log('SERVICE_ROLE_KEY=' + generateJWT(secret, serviceRolePayload));
EOF

# Generate coherent JWTs
JWT_OUTPUT=$(node /tmp/generate_supabase_jwts.js "$NEW_JWT_SECRET")
NEW_ANON_KEY=$(echo "$JWT_OUTPUT" | grep "ANON_KEY=" | cut -d'=' -f2)
NEW_SERVICE_ROLE_KEY=$(echo "$JWT_OUTPUT" | grep "SERVICE_ROLE_KEY=" | cut -d'=' -f2)

# Clean up temp file
rm /tmp/generate_supabase_jwts.js

echo "✅ Coherent JWTs generated"

# Update .env file
sed -i "s/JWT_SECRET=.*/JWT_SECRET=$NEW_JWT_SECRET/" .env
sed -i "s/ANON_KEY=.*/ANON_KEY=$NEW_ANON_KEY/" .env  
sed -i "s/SERVICE_ROLE_KEY=.*/SERVICE_ROLE_KEY=$NEW_SERVICE_ROLE_KEY/" .env

echo "✅ .env file updated"

# Rotate all Supabase database passwords
echo "🔑 Rotating Supabase database passwords..."
NEW_POSTGRES_PASSWORD=$(openssl rand -base64 24 | tr -d '=+/' | cut -c1-20)
NEW_AUTHENTICATOR_PASSWORD=$(openssl rand -base64 24 | tr -d '=+/' | cut -c1-20)
NEW_SUPABASE_AUTH_ADMIN_DB_PASSWORD=$(openssl rand -base64 24 | tr -d '=+/' | cut -c1-20)
NEW_SUPABASE_DB_PASSWORD=$(openssl rand -base64 24 | tr -d '=+/' | cut -c1-20)
NEW_SUPABASE_STORAGE_ADMIN_PASSWORD=$(openssl rand -base64 24 | tr -d '=+/' | cut -c1-20)

# Update all database passwords in .env
sed -i "s/POSTGRES_PASSWORD=.*/POSTGRES_PASSWORD=$NEW_POSTGRES_PASSWORD/" .env
sed -i "s/AUTHENTICATOR_PASSWORD=.*/AUTHENTICATOR_PASSWORD=$NEW_AUTHENTICATOR_PASSWORD/" .env
sed -i "s/SUPABASE_AUTH_ADMIN_DB_PASSWORD=.*/SUPABASE_AUTH_ADMIN_DB_PASSWORD=$NEW_SUPABASE_AUTH_ADMIN_DB_PASSWORD/" .env
sed -i "s/SUPABASE_DB_PASSWORD=.*/SUPABASE_DB_PASSWORD=$NEW_SUPABASE_DB_PASSWORD/" .env
sed -i "s/SUPABASE_STORAGE_ADMIN_PASSWORD=.*/SUPABASE_STORAGE_ADMIN_PASSWORD=$NEW_SUPABASE_STORAGE_ADMIN_PASSWORD/" .env

# Add SERVICE_ADMIN_ROLE_KEY to JWT rotation
sed -i "s/SERVICE_ADMIN_ROLE_KEY=.*/SERVICE_ADMIN_ROLE_KEY=$NEW_SERVICE_ADMIN_ROLE_KEY/" .env

# Rotate other independent secrets
NEW_QDRANT_API_KEY=$(openssl rand -base64 32 | tr -d '=+/')
NEW_DASHBOARD_PASSWORD=$(openssl rand -base64 12 | tr -d '=+/')

sed -i "s/QDRANT_API_KEY=.*/QDRANT_API_KEY=$NEW_QDRANT_API_KEY/" .env
sed -i "s/DASHBOARD_PASSWORD=.*/DASHBOARD_PASSWORD=$NEW_DASHBOARD_PASSWORD/" .env

echo "✅ All Supabase secrets rotated"

# Update PostgreSQL role passwords immediately
echo "🔐 Updating PostgreSQL role passwords..."
./scripts/update-database-passwords.sh

echo "🔄 Performing rolling restart..."

# Rolling restart to avoid downtime
echo "  → Attempting to restart services..."

# Try docker compose first, fallback to docker restart
if command -v docker &> /dev/null; then
    echo "    → Restarting Kong (API Gateway)..."
    if docker restart supabase-kong 2>/dev/null; then
        echo "    ✅ Kong restarted successfully"
    else
        echo "    ⚠️ Kong not running or restart failed"
    fi
    sleep 2

    echo "    → Restarting Auth service..."
    if docker restart supabase-auth 2>/dev/null; then
        echo "    ✅ Auth restarted successfully"
    else
        echo "    ⚠️ Auth not running or restart failed"
    fi
    sleep 2

    echo "    → Restarting REST API..."
    if docker restart supabase-rest 2>/dev/null; then
        echo "    ✅ REST API restarted successfully"
    else
        echo "    ⚠️ REST API not running or restart failed"
    fi
    sleep 2

    echo "    → Restarting Realtime..."
    if docker restart realtime-dev.supabase-realtime 2>/dev/null; then
        echo "    ✅ Realtime restarted successfully"
    else
        echo "    ⚠️ Realtime not running or restart failed"
    fi
    sleep 2

    echo "    → Restarting Storage..."
    if docker restart supabase-storage 2>/dev/null; then
        echo "    ✅ Storage restarted successfully"
    else
        echo "    ⚠️ Storage not running or restart failed"
    fi
else
    echo "    ⚠️ Docker not available, skipping service restarts"
    echo "    ℹ️ Please manually restart Supabase services to apply new secrets"
fi

echo "🎉 Supabase secrets rotation completed successfully!"
echo "📄 Backup available at: $BACKUP_FILE"
echo ""
echo "🔑 New credentials summary:"
echo "  - JWT_SECRET: Updated (coherent with keys)"
echo "  - ANON_KEY: Regenerated (signed with new secret)"
echo "  - SERVICE_ROLE_KEY: Regenerated (signed with new secret)"
echo "  - POSTGRES_PASSWORD: $NEW_POSTGRES_PASSWORD"
echo "  - QDRANT_API_KEY: Updated"
echo "  - DASHBOARD_PASSWORD: $NEW_DASHBOARD_PASSWORD"
echo ""
echo "⚠️  Update your applications with the new ANON_KEY!"
