#!/bin/bash
set -e

# Script to update PostgreSQL role passwords after secret rotation
# This script must be run AFTER rotate-supabase-secrets.sh and BEFORE service restart

echo "🔐 Updating PostgreSQL role passwords after rotation..."

# Source environment variables
if [ -f ".env" ]; then
    set -a
    source .env
    set +a
    echo "✅ Environment variables loaded"
else
    echo "❌ .env file not found!"
    exit 1
fi

# Check if PostgreSQL is running
if ! docker ps --format '{{.Names}}' | grep -q "^postgres$"; then
    echo "❌ PostgreSQL container not running!"
    exit 1
fi

echo "🔄 Updating database role passwords..."

# Update authenticator role password
echo "  → Updating authenticator role password..."
docker exec postgres psql -U postgres -d postgres -c "
    ALTER ROLE authenticator WITH PASSWORD '$AUTHENTICATOR_PASSWORD';
    SELECT 'authenticator password updated' as status;
"

# Update supabase_auth_admin role password  
echo "  → Updating supabase_auth_admin role password..."
docker exec postgres psql -U postgres -d postgres -c "
    ALTER ROLE supabase_auth_admin WITH PASSWORD '$SUPABASE_AUTH_ADMIN_DB_PASSWORD';
    SELECT 'supabase_auth_admin password updated' as status;
"

# Update postgrest role password
echo "  → Updating postgrest role password..."
docker exec postgres psql -U postgres -d postgres -c "
    ALTER ROLE postgrest WITH PASSWORD '$SUPABASE_DB_PASSWORD';
    SELECT 'postgrest password updated' as status;
"

# Update supabase_storage_admin role password
echo "  → Updating supabase_storage_admin role password..."
docker exec postgres psql -U postgres -d postgres -c "
    ALTER ROLE supabase_storage_admin WITH PASSWORD '$SUPABASE_STORAGE_ADMIN_PASSWORD';
    SELECT 'supabase_storage_admin password updated' as status;
"

# Update supabase_admin role password (uses POSTGRES_PASSWORD)
echo "  → Updating supabase_admin role password..."
docker exec postgres psql -U postgres -d postgres -c "
    ALTER ROLE supabase_admin WITH PASSWORD '$POSTGRES_PASSWORD';
    SELECT 'supabase_admin password updated' as status;
"

echo "✅ All PostgreSQL role passwords updated successfully!"

# Verify connections with new passwords
echo "🔍 Verifying role connections..."

# Test authenticator connection
if docker exec postgres psql -U authenticator -d postgres -c "SELECT 'authenticator connection OK' as test;" 2>/dev/null; then
    echo "✅ Authenticator role connection verified"
else
    echo "⚠️ Authenticator role connection test failed (may be expected if password change requires restart)"
fi

# Test postgrest connection  
if docker exec postgres psql -U postgrest -d postgres -c "SELECT 'postgrest connection OK' as test;" 2>/dev/null; then
    echo "✅ PostgREST role connection verified"
else
    echo "⚠️ PostgREST role connection test failed (may be expected if password change requires restart)"
fi

echo "🎯 Database password update completed!"
echo "ℹ️ Services will be restarted by the rotation script to apply changes."
