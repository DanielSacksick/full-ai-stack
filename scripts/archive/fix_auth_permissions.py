#!/usr/bin/env python3

"""
Script pour corriger les problu00e8mes d'authentification et de permissions pour le service Auth
"""

import os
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

def fix_auth_permissions():
    """Corrige les problu00e8mes d'authentification et de permissions pour le service Auth"""
    print("Correction des problu00e8mes d'authentification et de permissions pour le service Auth...")
    
    # 1. Cru00e9er un script SQL pour corriger les permissions
    sql_script = """
    -- Donner les privilu00e8ges de propriu00e9taire sur le schu00e9ma auth u00e0 supabase_auth_admin
    ALTER SCHEMA auth OWNER TO supabase_auth_admin;
    
    -- Donner les privilu00e8ges de propriu00e9taire sur tous les types dans le schu00e9ma auth
    DO $$
    DECLARE
        obj record;
    BEGIN
        FOR obj IN SELECT typname FROM pg_type t JOIN pg_namespace n ON t.typnamespace = n.oid WHERE n.nspname = 'auth'
        LOOP
            EXECUTE format('ALTER TYPE auth.%I OWNER TO supabase_auth_admin', obj.typname);
        END LOOP;
    END
    $$;
    
    -- Donner les privilu00e8ges de propriu00e9taire sur toutes les tables dans le schu00e9ma auth
    DO $$
    DECLARE
        obj record;
    BEGIN
        FOR obj IN SELECT tablename FROM pg_tables WHERE schemaname = 'auth'
        LOOP
            EXECUTE format('ALTER TABLE auth.%I OWNER TO supabase_auth_admin', obj.tablename);
        END LOOP;
    END
    $$;
    
    -- Donner les privilu00e8ges de propriu00e9taire sur toutes les su00e9quences dans le schu00e9ma auth
    DO $$
    DECLARE
        obj record;
    BEGIN
        FOR obj IN SELECT sequence_name FROM information_schema.sequences WHERE sequence_schema = 'auth'
        LOOP
            EXECUTE format('ALTER SEQUENCE auth.%I OWNER TO supabase_auth_admin', obj.sequence_name);
        END LOOP;
    END
    $$;
    
    -- Donner les privilu00e8ges de propriu00e9taire sur toutes les fonctions dans le schu00e9ma auth
    DO $$
    DECLARE
        obj record;
    BEGIN
        FOR obj IN SELECT p.proname, pg_get_function_identity_arguments(p.oid) AS args
                  FROM pg_proc p JOIN pg_namespace n ON p.pronamespace = n.oid
                  WHERE n.nspname = 'auth'
        LOOP
            EXECUTE format('ALTER FUNCTION auth.%I(%s) OWNER TO supabase_auth_admin', 
                          obj.proname, obj.args);
        END LOOP;
    END
    $$;
    """
    
    # u00c9crire le script SQL dans un fichier temporaire
    temp_sql_file = "/tmp/fix_auth_permissions.sql"
    with open(temp_sql_file, "w") as f:
        f.write(sql_script)
    
    # Copier le script SQL dans le conteneur Docker
    print("Copie du script SQL dans le conteneur Docker...")
    copy_cmd = f"docker cp {temp_sql_file} postgres:/tmp/fix_auth_permissions.sql"
    result = run_command(copy_cmd)
    if result is None:
        return False
    
    # Exécuter le script SQL dans le conteneur Docker
    print("Exécution du script SQL dans le conteneur Docker...")
    exec_cmd = "docker exec postgres psql -U postgres -f /tmp/fix_auth_permissions.sql"
    result = run_command(exec_cmd)
    if result is None:
        return False
    
    # Nettoyer le fichier temporaire
    os.remove(temp_sql_file)
    run_command("docker exec postgres rm -f /tmp/fix_auth_permissions.sql")
    
    # Redémarrer les services Supabase
    print("Redémarrage des services Supabase...")
    restart_cmd = "docker compose --env-file .env -f docker-compose.supabase.yml restart auth kong"
    result = run_command(restart_cmd)
    if result is None:
        return False
    
    print("Correction des problu00e8mes d'authentification et de permissions terminu00e9e.")
    return True

if __name__ == "__main__":
    if fix_auth_permissions():
        print("Correction des problu00e8mes d'authentification et de permissions terminu00e9e avec succu00e8s.")
        sys.exit(0)
    else:
        print("u00c9chec de la correction des problu00e8mes d'authentification et de permissions.")
        sys.exit(1)
