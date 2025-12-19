#!/usr/bin/env python3

"""
Script pour corriger la configuration du service Auth pour activer l'auto-confirmation des emails
"""

import os
import subprocess
import sys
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

def fix_auth_config():
    """Corrige la configuration du service Auth pour activer l'auto-confirmation des emails"""
    print("Correction de la configuration du service Auth...")
    
    # 1. Vu00e9rifier et mettre u00e0 jour les variables d'environnement dans le fichier .env
    env_file = os.path.join(os.getcwd(), '.env')
    try:
        with open(env_file, 'r') as f:
            env_content = f.read()
    except Exception as e:
        print(f"Erreur lors de la lecture du fichier {env_file}: {e}")
        return False
    
    # Vu00e9rifier et mettre u00e0 jour ENABLE_EMAIL_AUTOCONFIRM
    if re.search(r'^ENABLE_EMAIL_AUTOCONFIRM=', env_content, re.MULTILINE):
        env_content = re.sub(r'^ENABLE_EMAIL_AUTOCONFIRM=.*$', 'ENABLE_EMAIL_AUTOCONFIRM=true', env_content, flags=re.MULTILINE)
    else:
        env_content += "\nENABLE_EMAIL_AUTOCONFIRM=true"
    
    # Vu00e9rifier et mettre u00e0 jour ENABLE_EMAIL_SIGNUP
    if re.search(r'^ENABLE_EMAIL_SIGNUP=', env_content, re.MULTILINE):
        env_content = re.sub(r'^ENABLE_EMAIL_SIGNUP=.*$', 'ENABLE_EMAIL_SIGNUP=true', env_content, flags=re.MULTILINE)
    else:
        env_content += "\nENABLE_EMAIL_SIGNUP=true"
    
    # Vu00e9rifier et mettre u00e0 jour DISABLE_SIGNUP
    if re.search(r'^DISABLE_SIGNUP=', env_content, re.MULTILINE):
        env_content = re.sub(r'^DISABLE_SIGNUP=.*$', 'DISABLE_SIGNUP=false', env_content, flags=re.MULTILINE)
    else:
        env_content += "\nDISABLE_SIGNUP=false"
    
    # Vu00e9rifier et mettre u00e0 jour SITE_URL
    if re.search(r'^SITE_URL=', env_content, re.MULTILINE):
        env_content = re.sub(r'^SITE_URL=.*$', 'SITE_URL=http://localhost:3030', env_content, flags=re.MULTILINE)
    else:
        env_content += "\nSITE_URL=http://localhost:3030"
    
    # Vu00e9rifier et mettre u00e0 jour ADDITIONAL_REDIRECT_URLS
    if re.search(r'^ADDITIONAL_REDIRECT_URLS=', env_content, re.MULTILINE):
        env_content = re.sub(r'^ADDITIONAL_REDIRECT_URLS=.*$', 'ADDITIONAL_REDIRECT_URLS=http://localhost:3030', env_content, flags=re.MULTILINE)
    else:
        env_content += "\nADDITIONAL_REDIRECT_URLS=http://localhost:3030"
    
    # u00c9crire les modifications dans le fichier .env
    try:
        with open(env_file, 'w') as f:
            f.write(env_content)
        print(f"Fichier {env_file} mis u00e0 jour avec succu00e8s")
    except Exception as e:
        print(f"Erreur lors de l'u00e9criture du fichier {env_file}: {e}")
        return False
    
    # 2. Modifier le fichier Auth.tsx pour ajouter l'option autoconfirm
    auth_file = os.path.join(os.getcwd(), 'frontend', 'src', 'pages', 'Auth.tsx')
    try:
        with open(auth_file, 'r') as f:
            auth_content = f.read()
    except Exception as e:
        print(f"Erreur lors de la lecture du fichier {auth_file}: {e}")
        return False
    
    # Modifier la fonction signUp pour ajouter l'option options
    if 'const { error } = await supabase.auth.signUp({' in auth_content:
        auth_content = auth_content.replace(
            'const { error } = await supabase.auth.signUp({\n          email,\n          password,\n        });',
            'const { error } = await supabase.auth.signUp({\n          email,\n          password,\n        }, {\n          emailRedirectTo: window.location.origin,\n        });'
        )
        
        try:
            with open(auth_file, 'w') as f:
                f.write(auth_content)
            print(f"Fichier {auth_file} mis u00e0 jour avec succu00e8s")
        except Exception as e:
            print(f"Erreur lors de l'u00e9criture du fichier {auth_file}: {e}")
            return False
    
    # 3. Redu00e9marrer les services Supabase
    print("Redu00e9marrage des services Supabase...")
    restart_cmd = "docker compose --env-file .env -f docker-compose.supabase.yml restart auth kong"
    result = run_command(restart_cmd)
    if result is None:
        return False
    
    # 4. Redu00e9marrer le frontend
    print("Redu00e9marrage du frontend...")
    restart_frontend_cmd = "docker compose -f docker-compose.frontend.yml up -d --build"
    result = run_command(restart_frontend_cmd)
    if result is None:
        return False
    
    print("Configuration du service Auth corrigu00e9e avec succu00e8s")
    return True

if __name__ == "__main__":
    if fix_auth_config():
        print("Correction de la configuration du service Auth terminu00e9e avec succu00e8s")
        sys.exit(0)
    else:
        print("u00c9chec de la correction de la configuration du service Auth")
        sys.exit(1)
