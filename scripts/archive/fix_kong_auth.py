#!/usr/bin/env python3

"""
Script pour corriger la configuration de Kong pour l'authentification
"""

import os
import subprocess
import sys
import yaml
import re

def run_command(command):
    """Exu00e9cute une commande shell et retourne le ru00e9sultat"""
    try:
        result = subprocess.run(command, shell=True, check=True, capture_output=True, text=True)
        return result.stdout
    except subprocess.CalledProcessError as e:
        print(f"Erreur lors de l'exu00e9cution de la commande: {e}")
        print(f"Sortie d'erreur: {e.stderr}")
        return None

def fix_kong_auth():
    """Corrige la configuration de Kong pour l'authentification"""
    print("Correction de la configuration de Kong pour l'authentification...")
    
    # 1. Lire le fichier kong.yml
    kong_file = os.path.join(os.getcwd(), 'kong.yml')
    try:
        with open(kong_file, 'r') as f:
            kong_config = yaml.safe_load(f)
    except Exception as e:
        print(f"Erreur lors de la lecture du fichier {kong_file}: {e}")
        return False
    
    # 2. Vu00e9rifier et corriger la configuration des routes pour auth-v1-open
    auth_open_route_found = False
    for service in kong_config.get('services', []):
        if service.get('name') == 'auth-v1-open':
            auth_open_route_found = True
            # Vu00e9rifier si la route est correctement configuru00e9e
            for route in service.get('routes', []):
                if route.get('name') == 'auth-v1-open':
                    # Vu00e9rifier les chemins
                    paths = route.get('paths', [])
                    if '/auth/v1/verify' in paths and '/auth/v1/signup' not in paths:
                        print("Ajout du chemin /auth/v1/signup u00e0 la route auth-v1-open")
                        paths.append('/auth/v1/signup')
                        paths.append('/auth/v1/token')
                    break
            break
    
    if not auth_open_route_found:
        print("La route auth-v1-open n'a pas u00e9tu00e9 trouvu00e9e, ajout...")
        # Ajouter la configuration pour auth-v1-open
        auth_open_service = {
            'name': 'auth-v1-open',
            'url': 'http://auth:9999',
            'routes': [
                {
                    'name': 'auth-v1-open',
                    'strip_path': True,
                    'paths': ['/auth/v1/verify', '/auth/v1/signup', '/auth/v1/token']
                }
            ],
            'plugins': [
                {'name': 'cors'}
            ]
        }
        kong_config.setdefault('services', []).append(auth_open_service)
    
    # 3. u00c9crire la configuration mise u00e0 jour dans le fichier kong.yml
    try:
        with open(kong_file, 'w') as f:
            yaml.dump(kong_config, f, default_flow_style=False)
        print(f"Fichier {kong_file} mis u00e0 jour avec succu00e8s")
    except Exception as e:
        print(f"Erreur lors de l'u00e9criture du fichier {kong_file}: {e}")
        return False
    
    # 4. Redu00e9marrer le service Kong
    print("Redu00e9marrage du service Kong...")
    restart_cmd = "docker compose --env-file .env -f docker-compose.supabase.yml restart kong"
    result = run_command(restart_cmd)
    if result is None:
        return False
    
    # 5. Vu00e9rifier que Kong a bien redu00e9marru00e9
    print("Vu00e9rification que Kong a bien redu00e9marru00e9...")
    check_cmd = "docker ps | grep supabase-kong"
    result = run_command(check_cmd)
    if result is None or "Up" not in result:
        print("Kong n'a pas redu00e9marru00e9 correctement")
        return False
    
    print("Kong a u00e9tu00e9 redu00e9marru00e9 avec succu00e8s")
    return True

if __name__ == "__main__":
    if fix_kong_auth():
        print("Correction de la configuration de Kong pour l'authentification terminu00e9e avec succu00e8s")
        sys.exit(0)
    else:
        print("u00c9chec de la correction de la configuration de Kong pour l'authentification")
        sys.exit(1)
