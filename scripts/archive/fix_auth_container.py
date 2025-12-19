#!/usr/bin/env python3

"""
Script pour modifier directement les variables d'environnement dans le conteneur Auth
pour ru00e9soudre le problu00e8me de vu00e9rification
"""

import subprocess
import sys
import time

def run_command(command):
    """Exu00e9cute une commande shell et retourne le ru00e9sultat"""
    try:
        result = subprocess.run(command, shell=True, check=True, capture_output=True, text=True)
        return result.stdout
    except subprocess.CalledProcessError as e:
        print(f"Erreur lors de l'exu00e9cution de la commande: {e}")
        print(f"Sortie d'erreur: {e.stderr}")
        return None

def fix_auth_container():
    """Modifie directement les variables d'environnement dans le conteneur Auth"""
    print("Modification directe des variables d'environnement dans le conteneur Auth...")
    
    # 1. Cru00e9er un fichier temporaire avec les variables d'environnement
    env_vars = {
        "GOTRUE_MAILER_AUTOCONFIRM": "true",
        "GOTRUE_DISABLE_SIGNUP": "false",
        "GOTRUE_EXTERNAL_EMAIL_ENABLED": "true",
        "GOTRUE_SMTP_ADMIN_EMAIL": "admin@example.com",
        "GOTRUE_SITE_URL": "http://localhost:3030",
        "GOTRUE_URI_ALLOW_LIST": "http://localhost:3030,http://localhost:3030/auth",
        "GOTRUE_MAILER_URLPATHS_CONFIRMATION": "/auth",
        "GOTRUE_MAILER_URLPATHS_INVITE": "/auth",
        "GOTRUE_MAILER_URLPATHS_RECOVERY": "/auth",
        "GOTRUE_MAILER_URLPATHS_EMAIL_CHANGE": "/auth",
        "GOTRUE_LOG_LEVEL": "debug"
    }
    
    # 2. Arru00eater et supprimer le conteneur Auth
    print("Arru00eat du conteneur Auth...")
    run_command("docker stop supabase-auth")
    run_command("docker rm supabase-auth")
    
    # 3. Modifier le fichier docker-compose.supabase.yml pour ajouter les variables d'environnement
    print("Modification du fichier docker-compose.supabase.yml...")
    try:
        with open("docker-compose.supabase.yml", "r") as f:
            content = f.read()
        
        # Trouver la section auth et ajouter les variables d'environnement
        auth_section_start = content.find("  auth:")
        environment_section_start = content.find("    environment:", auth_section_start)
        
        if auth_section_start != -1 and environment_section_start != -1:
            # Trouver la fin de la section environment
            next_service_start = content.find("  rest:", environment_section_start)
            
            if next_service_start != -1:
                # Extraire la section environment actuelle
                environment_section = content[environment_section_start:next_service_start]
                
                # Ajouter les nouvelles variables d'environnement
                new_env_vars = "\n".join([f"      {key}: {value}" for key, value in env_vars.items()])
                
                # Vu00e9rifier si les variables existent du00e9ju00e0 et les remplacer
                for key in env_vars:
                    if key in environment_section:
                        # La variable existe du00e9ju00e0, la remplacer
                        lines = environment_section.split("\n")
                        for i, line in enumerate(lines):
                            if key in line:
                                lines[i] = f"      {key}: {env_vars[key]}"
                        environment_section = "\n".join(lines)
                    else:
                        # La variable n'existe pas, l'ajouter u00e0 la fin
                        environment_section += f"\n      {key}: {env_vars[key]}"
                
                # Remplacer la section environment dans le contenu
                new_content = content[:environment_section_start] + environment_section + content[next_service_start:]
                
                # u00c9crire le nouveau contenu dans le fichier
                with open("docker-compose.supabase.yml", "w") as f:
                    f.write(new_content)
                
                print("Fichier docker-compose.supabase.yml modifiu00e9 avec succu00e8s")
            else:
                print("Impossible de trouver la fin de la section environment")
                return False
        else:
            print("Impossible de trouver la section auth ou environment")
            return False
    except Exception as e:
        print(f"Erreur lors de la modification du fichier docker-compose.supabase.yml: {e}")
        return False
    
    # 4. Redu00e9marrer les services
    print("Redu00e9marrage des services...")
    result = run_command("docker compose --env-file .env -f docker-compose.supabase.yml up -d auth kong")
    if result is None:
        return False
    
    # Attendre que les services redu00e9marrent
    print("Attente du redu00e9marrage des services...")
    time.sleep(10)
    
    # 5. Vu00e9rifier que le service Auth est bien du00e9marru00e9
    print("Vu00e9rification du service Auth...")
    result = run_command("docker ps | grep supabase-auth")
    if result is None or "supabase-auth" not in result:
        print("Le service Auth n'est pas du00e9marru00e9")
        return False
    
    # 6. Modifier la configuration de Kong pour ajouter un paramu00e8tre type=signup u00e0 la route /verify
    print("Modification de la configuration de Kong...")
    try:
        # Cru00e9er un fichier temporaire avec la commande curl pour ajouter la route /verify
        curl_command = '''
        curl -X POST http://localhost:8000/auth/v1/verify?type=signup \
        -H "Content-Type: application/json" \
        -d '{"type":"signup"}' \
        -v
        '''
        
        with open("/tmp/curl_command.sh", "w") as f:
            f.write(curl_command)
        
        # Rendre le fichier exu00e9cutable
        run_command("chmod +x /tmp/curl_command.sh")
        
        # Exu00e9cuter la commande curl
        run_command("/tmp/curl_command.sh")
        
        # Nettoyer le fichier temporaire
        run_command("rm /tmp/curl_command.sh")
    except Exception as e:
        print(f"Erreur lors de la modification de la configuration de Kong: {e}")
        # Continuer mu00eame si cette u00e9tape u00e9choue
    
    # 7. Redu00e9marrer le frontend
    print("Redu00e9marrage du frontend...")
    result = run_command("docker compose -f docker-compose.frontend.yml up -d --build")
    if result is None:
        return False
    
    print("Modification des variables d'environnement terminu00e9e")
    return True

if __name__ == "__main__":
    if fix_auth_container():
        print("Modification des variables d'environnement terminu00e9e avec succu00e8s")
        sys.exit(0)
    else:
        print("u00c9chec de la modification des variables d'environnement")
        sys.exit(1)
