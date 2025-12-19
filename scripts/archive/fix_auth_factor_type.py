#!/usr/bin/env python3

"""
Script pour corriger spu00e9cifiquement le problu00e8me avec le type auth.factor_type
"""

import subprocess
import sys

def run_command(command):
    """Exu00e9cute une commande shell et retourne le ru00e9sultat"""
    try:
        result = subprocess.run(command, shell=True, check=True, capture_output=True, text=True)
        return result.stdout
    except subprocess.CalledProcessError as e:
        print(f"Erreur lors de l'exu00e9cution de la commande: {e}")
        print(f"Sortie d'erreur: {e.stderr}")
        return None

def fix_auth_factor_type():
    """Corrige spu00e9cifiquement le problu00e8me avec le type auth.factor_type"""
    print("Correction du problu00e8me avec le type auth.factor_type...")
    
    # 1. Cru00e9er un script SQL pour corriger les permissions sur auth.factor_type
    sql_script = """
    -- Vu00e9rifier si le type auth.factor_type existe
    DO $$
    BEGIN
        IF EXISTS (SELECT 1 FROM pg_type t JOIN pg_namespace n ON t.typnamespace = n.oid WHERE t.typname = 'factor_type' AND n.nspname = 'auth') THEN
            -- Donner les privilu00e8ges de propriu00e9taire sur le type auth.factor_type u00e0 supabase_auth_admin
            ALTER TYPE auth.factor_type OWNER TO supabase_auth_admin;
            
            -- Vu00e9rifier si la valeur 'phone' existe du00e9ju00e0 dans le type
            -- Si elle n'existe pas, l'ajouter manuellement
            IF NOT EXISTS (
                SELECT 1 FROM pg_enum e 
                JOIN pg_type t ON e.enumtypid = t.oid 
                JOIN pg_namespace n ON t.typnamespace = n.oid 
                WHERE t.typname = 'factor_type' 
                AND n.nspname = 'auth' 
                AND e.enumlabel = 'phone'
            ) THEN
                -- Recru00e9er le type avec toutes les valeurs nu00e9cessaires
                CREATE TYPE auth.factor_type_new AS ENUM ('totp', 'webauthn', 'phone');
                
                -- Mettre u00e0 jour les tables qui utilisent ce type
                ALTER TABLE auth.mfa_factors 
                    ALTER COLUMN factor_type TYPE auth.factor_type_new 
                    USING factor_type::text::auth.factor_type_new;
                
                -- Supprimer l'ancien type
                DROP TYPE auth.factor_type;
                
                -- Renommer le nouveau type
                ALTER TYPE auth.factor_type_new RENAME TO factor_type;
                
                -- Donner les privilu00e8ges au bon utilisateur
                ALTER TYPE auth.factor_type OWNER TO supabase_auth_admin;
            END IF;
        ELSE
            -- Cru00e9er le type s'il n'existe pas
            CREATE TYPE auth.factor_type AS ENUM ('totp', 'webauthn', 'phone');
            ALTER TYPE auth.factor_type OWNER TO supabase_auth_admin;
        END IF;
        
        -- Ajouter la colonne phone u00e0 auth.mfa_factors si elle n'existe pas
        IF NOT EXISTS (
            SELECT 1 FROM information_schema.columns 
            WHERE table_schema = 'auth' 
            AND table_name = 'mfa_factors' 
            AND column_name = 'phone'
        ) THEN
            ALTER TABLE auth.mfa_factors ADD COLUMN phone text UNIQUE DEFAULT NULL;
        END IF;
        
        -- Ajouter la colonne otp_code u00e0 auth.mfa_challenges si elle n'existe pas
        IF NOT EXISTS (
            SELECT 1 FROM information_schema.columns 
            WHERE table_schema = 'auth' 
            AND table_name = 'mfa_challenges' 
            AND column_name = 'otp_code'
        ) THEN
            ALTER TABLE auth.mfa_challenges ADD COLUMN otp_code text NULL;
        END IF;
        
        -- Cru00e9er l'index unique_verified_phone_factor s'il n'existe pas
        IF NOT EXISTS (
            SELECT 1 FROM pg_indexes 
            WHERE schemaname = 'auth' 
            AND tablename = 'mfa_factors' 
            AND indexname = 'unique_verified_phone_factor'
        ) THEN
            CREATE UNIQUE INDEX unique_verified_phone_factor ON auth.mfa_factors (user_id, phone);
        END IF;
        
        -- S'assurer que les tables ont le bon propriu00e9taire
        ALTER TABLE auth.mfa_factors OWNER TO supabase_auth_admin;
        ALTER TABLE auth.mfa_challenges OWNER TO supabase_auth_admin;
    END
    $$;
    """
    
    # u00c9crire le script SQL dans un fichier temporaire
    temp_sql_file = "/tmp/fix_auth_factor_type.sql"
    with open(temp_sql_file, "w") as f:
        f.write(sql_script)
    
    # Copier le script SQL dans le conteneur Docker
    print("Copie du script SQL dans le conteneur Docker...")
    copy_cmd = f"docker cp {temp_sql_file} postgres:/tmp/fix_auth_factor_type.sql"
    result = run_command(copy_cmd)
    if result is None:
        return False
    
    # Exu00e9cuter le script SQL dans le conteneur Docker
    print("Exu00e9cution du script SQL dans le conteneur Docker...")
    exec_cmd = "docker exec postgres psql -U postgres -f /tmp/fix_auth_factor_type.sql"
    result = run_command(exec_cmd)
    if result is None:
        return False
    
    # Redu00e9marrer le service Auth
    print("Redu00e9marrage du service Auth...")
    restart_cmd = "docker compose --env-file .env -f docker-compose.supabase.yml restart auth"
    result = run_command(restart_cmd)
    if result is None:
        return False
    
    print("Correction du problu00e8me avec le type auth.factor_type terminu00e9e.")
    return True

if __name__ == "__main__":
    if fix_auth_factor_type():
        print("Correction du problu00e8me avec le type auth.factor_type terminu00e9e avec succu00e8s.")
        sys.exit(0)
    else:
        print("u00c9chec de la correction du problu00e8me avec le type auth.factor_type.")
        sys.exit(1)
