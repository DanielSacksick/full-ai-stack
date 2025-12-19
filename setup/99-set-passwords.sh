#!/bin/bash
set -e # Exit immediately if a command exits with a non-zero status.

echo "⏳ Setting password for the 'authenticator' role..."

# Set password for authenticator using AUTHENTICATOR_PASSWORD env var
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-EOSQL
    -- Check if the role exists before altering
    DO \$\$
    BEGIN
        IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticator') THEN
            ALTER ROLE authenticator WITH LOGIN PASSWORD '${AUTHENTICATOR_PASSWORD}';
            RAISE NOTICE 'Password set for role authenticator.';
        ELSE
            RAISE NOTICE 'Role authenticator does not exist, skipping password set.';
        END IF;
    END
    \$\$;
EOSQL

echo "⏳ Setting password for the 'supabase_auth_admin' role..."
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-EOSQL
    DO \$\$
    BEGIN
        IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'supabase_auth_admin') THEN
            ALTER ROLE supabase_auth_admin WITH LOGIN PASSWORD '${SUPABASE_AUTH_ADMIN_DB_PASSWORD}';
            RAISE NOTICE 'Password set for role supabase_auth_admin.';
        ELSE
            RAISE NOTICE 'Role supabase_auth_admin does not exist, skipping password set.';
        END IF;
    END
    \$\$;
EOSQL

echo "⏳ Setting password for the 'postgrest' role..."
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-EOSQL
    DO \$\$
    BEGIN
        IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'postgrest') THEN
            ALTER ROLE postgrest WITH LOGIN PASSWORD '${POSTGRES_PASSWORD}';
            RAISE NOTICE 'Password set for role postgrest.';
        ELSE
            RAISE NOTICE 'Role postgrest does not exist, skipping password set.';
        END IF;
    END
    \$\$;
EOSQL

echo "⏳ Setting password for the 'supabase_storage_admin' role..."
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-EOSQL
    DO \$\$
    BEGIN
        IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'supabase_storage_admin') THEN
            ALTER ROLE supabase_storage_admin WITH LOGIN PASSWORD '${SUPABASE_STORAGE_ADMIN_PASSWORD}';
            RAISE NOTICE 'Password set for role supabase_storage_admin.';
        ELSE
            RAISE NOTICE 'Role supabase_storage_admin does not exist, skipping password set.';
        END IF;
    END
    \$\$;
EOSQL

echo "⏳ Setting password for the 'supabase_admin' role..."
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-EOSQL
    DO \$\$
    BEGIN
        IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'supabase_admin') THEN
            ALTER ROLE supabase_admin WITH LOGIN PASSWORD '${POSTGRES_PASSWORD}';
            RAISE NOTICE 'Password set for role supabase_admin.';
        ELSE
            RAISE NOTICE 'Role supabase_admin does not exist, skipping password set.';
        END IF;
    END
    \$\$;
EOSQL

echo "✅ Password script finished."
