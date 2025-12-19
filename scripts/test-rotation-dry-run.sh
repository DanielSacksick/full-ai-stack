#!/bin/bash
set -e

# Dry-run test for secrets rotation
# Shows what would be changed without modifying files

echo "🧪 Testing secrets rotation (DRY RUN)"
echo "======================================"

# Generate test secrets
TEST_JWT_SECRET=$(openssl rand -hex 32)
echo "✅ Would generate JWT_SECRET: ${TEST_JWT_SECRET:0:16}..."

# Create test JWT generation
cat > /tmp/test_jwt_gen.js << 'EOF'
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
const exp = iat + (10 * 365 * 24 * 60 * 60);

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

# Generate test JWTs
JWT_OUTPUT=$(node /tmp/test_jwt_gen.js "$TEST_JWT_SECRET")
TEST_ANON_KEY=$(echo "$JWT_OUTPUT" | grep "ANON_KEY=" | cut -d'=' -f2)
TEST_SERVICE_ROLE_KEY=$(echo "$JWT_OUTPUT" | grep "SERVICE_ROLE_KEY=" | cut -d'=' -f2)

rm /tmp/test_jwt_gen.js

echo "✅ Would generate ANON_KEY: ${TEST_ANON_KEY:0:50}..."
echo "✅ Would generate SERVICE_ROLE_KEY: ${TEST_SERVICE_ROLE_KEY:0:50}..."

# Generate other test secrets
TEST_POSTGRES_PASSWORD=$(openssl rand -base64 16 | tr -d '=+/' | cut -c1-16)
TEST_QDRANT_KEY=$(openssl rand -base64 32 | tr -d '=+/')
TEST_DASHBOARD_PASSWORD=$(openssl rand -base64 12 | tr -d '=+/')

echo "✅ Would generate POSTGRES_PASSWORD: $TEST_POSTGRES_PASSWORD"
echo "✅ Would generate QDRANT_API_KEY: ${TEST_QDRANT_KEY:0:20}..."
echo "✅ Would generate DASHBOARD_PASSWORD: $TEST_DASHBOARD_PASSWORD"

echo ""
echo "📄 Current .env values:"
if [ -f .env ]; then
    echo "  JWT_SECRET: $(grep '^JWT_SECRET=' .env | cut -d'=' -f2 | cut -c1-16)..."
    echo "  ANON_KEY: $(grep '^ANON_KEY=' .env | cut -d'=' -f2 | cut -c1-50)..."
    echo "  SERVICE_ROLE_KEY: $(grep '^SERVICE_ROLE_KEY=' .env | cut -d'=' -f2 | cut -c1-50)..."
    echo "  POSTGRES_PASSWORD: $(grep '^POSTGRES_PASSWORD=' .env | cut -d'=' -f2)"
else
    echo "  ⚠️ .env file not found"
fi

echo ""
echo "🔄 Would restart these services:"
echo "  - kong (API Gateway)"
echo "  - auth (Supabase Auth)"
echo "  - rest (PostgREST)"
echo "  - realtime (Supabase Realtime)"
echo "  - storage (Supabase Storage)"

echo ""
echo "✅ Dry run completed successfully!"
echo "💡 To execute real rotation: ./scripts/rotate-supabase-secrets.sh"
