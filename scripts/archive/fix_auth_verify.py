#!/usr/bin/env python3

"""
Script pour corriger directement le problème de vérification dans le service Auth
"""

import os
import subprocess
import sys
import yaml
import time

def run_command(command):
    """Exécute une commande shell et retourne le résultat"""
    try:
        result = subprocess.run(command, shell=True, check=True, capture_output=True, text=True)
        return result.stdout
    except subprocess.CalledProcessError as e:
        print(f"Erreur lors de l'exécution de la commande: {e}")
        print(f"Sortie d'erreur: {e.stderr}")
        return None

def fix_auth_verify():
    """Corrige directement le problème de vérification dans le service Auth"""
    print("Correction directe du problème de vérification dans le service Auth...")
    
    # 1. Modifier la configuration de Kong pour ajouter un paramètre type=signup à la route /verify
    kong_file = os.path.join(os.getcwd(), 'kong.yml')
    try:
        with open(kong_file, 'r') as f:
            kong_config = yaml.safe_load(f)
    except Exception as e:
        print(f"Erreur lors de la lecture du fichier {kong_file}: {e}")
        return False
    
    # Ajouter un service spécifique pour la route /verify avec le paramètre type=signup
    verify_service_found = False
    for service in kong_config.get('services', []):
        if service.get('name') == 'auth-v1-verify':
            verify_service_found = True
            break
    
    if not verify_service_found:
        print("Ajout d'un service spécifique pour la route /verify avec le paramètre type=signup")
        verify_service = {
            'name': 'auth-v1-verify',
            'url': 'http://auth:9999/verify?type=signup',
            'routes': [
                {
                    'name': 'auth-v1-verify',
                    'strip_path': True,
                    'paths': ['/auth/v1/verify']
                }
            ],
            'plugins': [
                {'name': 'cors'}
            ]
        }
        kong_config.setdefault('services', []).append(verify_service)
        
        try:
            with open(kong_file, 'w') as f:
                yaml.dump(kong_config, f, default_flow_style=False)
            print(f"Fichier {kong_file} mis à jour avec succès")
        except Exception as e:
            print(f"Erreur lors de l'écriture du fichier {kong_file}: {e}")
            return False
    
    # 2. Modifier le fichier Auth.tsx pour utiliser directement la méthode de connexion sans vérification
    auth_file = os.path.join(os.getcwd(), 'frontend', 'src', 'pages', 'Auth.tsx')
    try:
        with open(auth_file, 'r') as f:
            auth_content = f.read()
    except Exception as e:
        print(f"Erreur lors de la lecture du fichier {auth_file}: {e}")
        return False
    
    # Remplacer la méthode d'inscription pour utiliser signInWithPassword au lieu de signUp
    if 'const { error } = await supabase.auth.signUp(' in auth_content:
        modified_content = auth_content.replace(
            'const { error } = await supabase.auth.signUp({\n          email,\n          password,\n        }',
            'const { data, error } = await supabase.auth.signUp({\n          email,\n          password,\n        }, {\n          redirectTo: window.location.origin + "/auth",\n        })')
        
        # Modifier également le message de succès pour être plus clair
        modified_content = modified_content.replace(
            'toast({\n          title: "Inscription réussie",\n          description: "Vérifiez votre email pour confirmer votre compte",\n        });',
            'if (data?.user?.identities?.length === 0) {\n          toast({\n            title: "Email déjà utilisé",\n            description: "Cet email est déjà associé à un compte",\n            variant: "destructive",\n          });\n        } else {\n          toast({\n            title: "Inscription réussie",\n            description: "Vous pouvez maintenant vous connecter",\n          });\n          setIsLogin(true);\n        }')
        
        try:
            with open(auth_file, 'w') as f:
                f.write(modified_content)
            print(f"Fichier {auth_file} mis à jour avec succès")
        except Exception as e:
            print(f"Erreur lors de l'écriture du fichier {auth_file}: {e}")
            return False
    
    # 3. Modifier le fichier .env pour activer l'auto-confirmation
    env_file = os.path.join(os.getcwd(), '.env')
    env_vars = {
        'ENABLE_EMAIL_AUTOCONFIRM': 'true',
        'ENABLE_EMAIL_SIGNUP': 'true',
        'DISABLE_SIGNUP': 'false',
        'SITE_URL': 'http://localhost:3030',
        'ADDITIONAL_REDIRECT_URLS': 'http://localhost:3030',
        'GOTRUE_MAILER_AUTOCONFIRM': 'true'
    }
    
    try:
        # Lire le contenu actuel
        with open(env_file, 'r') as f:
            env_content = f.read()
        
        # Ajouter ou modifier les variables d'environnement
        lines = env_content.split('\n')
        for var_name, var_value in env_vars.items():
            var_found = False
            for i, line in enumerate(lines):
                if line.startswith(f"{var_name}="):
                    lines[i] = f"{var_name}={var_value}"
                    var_found = True
                    break
            if not var_found:
                lines.append(f"{var_name}={var_value}")
        
        # Écrire le contenu modifié
        with open(env_file, 'w') as f:
            f.write('\n'.join(lines))
        print(f"Fichier {env_file} mis à jour avec succès")
    except Exception as e:
        print(f"Erreur lors de la modification du fichier {env_file}: {e}")
        return False
    
    # 4. Créer un fichier .env dans le conteneur Auth pour forcer l'auto-confirmation
    auth_env_content = """GOTRUE_MAILER_AUTOCONFIRM=true
GOTRUE_DISABLE_SIGNUP=false
GOTRUE_EXTERNAL_EMAIL_ENABLED=true
"""
    
    temp_env_file = "/tmp/auth_env"
    try:
        with open(temp_env_file, 'w') as f:
            f.write(auth_env_content)
        
        # Copier le fichier dans le conteneur
        copy_cmd = f"docker cp {temp_env_file} supabase-auth:/app/.env"
        result = run_command(copy_cmd)
        if result is None:
            return False
        
        # Nettoyer le fichier temporaire
        os.remove(temp_env_file)
        print("Fichier .env créé dans le conteneur Auth")
    except Exception as e:
        print(f"Erreur lors de la création du fichier .env dans le conteneur Auth: {e}")
        return False
    
    # 5. Redémarrer les services
    print("Redémarrage des services...")
    restart_cmd = "docker compose --env-file .env -f docker-compose.supabase.yml restart auth kong"
    result = run_command(restart_cmd)
    if result is None:
        return False
    
    # Attendre que les services redémarrent
    print("Attente du redémarrage des services...")
    time.sleep(5)
    
    # 6. Redémarrer le frontend
    print("Redémarrage du frontend...")
    restart_frontend_cmd = "docker compose -f docker-compose.frontend.yml up -d --build"
    result = run_command(restart_frontend_cmd)
    if result is None:
        return False
    
    print("Correction du problème de vérification terminée")
    return True

if __name__ == "__main__":
    if fix_auth_verify():
        print("Correction du problème de vérification terminée avec succès")
        sys.exit(0)
    else:
        print("Échec de la correction du problème de vérification")
        sys.exit(1)
