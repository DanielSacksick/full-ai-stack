#!/usr/bin/env python3

"""
Script d'initialisation pour configurer et démarrer l'application

Ce script remplace tous les scripts de correction individuels et applique
toutes les modifications nécessaires pour que l'application fonctionne correctement.
"""

import os
import re
import subprocess
import sys
import time
import yaml
from pathlib import Path

# Couleurs pour les messages
COLORS = {
    'HEADER': '\033[95m',
    'BLUE': '\033[94m',
    'GREEN': '\033[92m',
    'WARNING': '\033[93m',
    'FAIL': '\033[91m',
    'ENDC': '\033[0m',
    'BOLD': '\033[1m'
}


def print_header(message):
    """Affiche un message d'en-tête"""
    print(f"\n{COLORS['HEADER']}{COLORS['BOLD']}=== {message} ==={COLORS['ENDC']}")


def print_step(message):
    """Affiche un message d'étape"""
    print(f"{COLORS['BLUE']}→ {message}{COLORS['ENDC']}")


def print_success(message):
    """Affiche un message de succès"""
    print(f"{COLORS['GREEN']}✓ {message}{COLORS['ENDC']}")


def print_warning(message):
    """Affiche un message d'avertissement"""
    print(f"{COLORS['WARNING']}⚠ {message}{COLORS['ENDC']}")


def print_error(message):
    """Affiche un message d'erreur"""
    print(f"{COLORS['FAIL']}✗ {message}{COLORS['ENDC']}")


def run_command(command, cwd=None):
    """Exécute une commande shell et retourne le résultat"""
    try:
        print_step(f"Exécution de la commande: {command}")
        result = subprocess.run(command, shell=True, check=True, capture_output=True, text=True, cwd=cwd)
        return result.stdout
    except subprocess.CalledProcessError as e:
        print_error(f"Erreur lors de l'exécution de la commande: {e}")
        print_error(f"Sortie d'erreur: {e.stderr}")
        return None


def check_docker_running():
    """Vérifie si Docker est en cours d'exécution"""
    print_header("Vérification de Docker")
    result = run_command("docker info")
    if result is None:
        print_error("Docker n'est pas en cours d'exécution. Veuillez démarrer Docker et réessayer.")
        return False
    print_success("Docker est en cours d'exécution")
    return True


def setup_env_file():
    """Vérifie la présence des variables essentielles dans le fichier .env principal"""
    print_header("Vérification du fichier .env principal")
    env_file = Path(os.getcwd()) / '.env'

    if not env_file.exists():
        print_error(f"Le fichier .env n'existe pas à l'emplacement : {env_file}")
        print_warning("Veuillez créer un fichier .env basé sur .env.example ou la documentation.")
        return False

    print_step("Vérification des variables essentielles...")
    try:
        env_content = env_file.read_text()
    except Exception as e:
        print_error(f"Erreur lors de la lecture du fichier .env: {e}")
        return False

    essential_vars = [
        'POSTGRES_PASSWORD',
        'JWT_SECRET',
        'ANON_KEY',
        'SERVICE_ROLE_KEY'
        # Ajoutez d'autres variables essentielles si nécessaire
    ]

    missing_vars = []
    for var in essential_vars:
        # Recherche simple de la variable suivie d'un '=' au début d'une ligne
        if not re.search(f'^{var}=', env_content, re.MULTILINE):
            missing_vars.append(var)

    if missing_vars:
        print_error(f"Variables essentielles manquantes dans {env_file}:")
        for var in missing_vars:
            print_error(f"  - {var}")
        print_warning("Veuillez définir ces variables dans votre fichier .env.")
        return False

    print_success("Variables essentielles présentes dans le fichier .env")
    return True


def setup_frontend_env():
    """Configure le fichier .env du frontend"""
    print_header("Configuration du fichier .env du frontend")
    frontend_env_path = os.path.join(os.getcwd(), 'frontend', '.env')

    # Récupérer la valeur de ANON_KEY depuis le fichier .env principal
    try:
        with open(os.path.join(os.getcwd(), '.env'), 'r') as f:
            env_content = f.read()
    except Exception as e:
        print_error(f"Erreur lors de la lecture du fichier .env principal: {e}")
        return False

    # Extraire les valeurs avec regex
    anon_key_match = re.search(r'ANON_KEY=([^\n]+)', env_content)
    anon_key = anon_key_match.group(1) if anon_key_match else ""

    if not anon_key:
        print_error("Impossible de trouver ANON_KEY dans le fichier .env principal")
        return False

    # Créer ou mettre à jour le fichier .env dans le dossier frontend
    frontend_env_content = f"""VITE_SUPABASE_API_URL=http://localhost:8000
VITE_ANON_KEY={anon_key}
"""

    try:
        os.makedirs(os.path.dirname(frontend_env_path), exist_ok=True)
        with open(frontend_env_path, 'w') as f:
            f.write(frontend_env_content)
        print_success(f"Fichier {frontend_env_path} créé/mis à jour avec succès")
    except Exception as e:
        print_error(f"Erreur lors de la création/mise à jour du fichier {frontend_env_path}: {e}")
        return False

    return True


def configure_kong():
    """Configure Kong pour l'authentification"""
    print_header("Configuration de Kong pour l'authentification")
    kong_file = os.path.join(os.getcwd(), 'kong.yml')

    # Vérifier si le fichier kong.yml existe
    if not os.path.exists(kong_file):
        print_error(f"Le fichier {kong_file} n'existe pas")
        return False

    try:
        with open(kong_file, 'r') as f:
            kong_config = yaml.safe_load(f)
    except Exception as e:
        print_error(f"Erreur lors de la lecture du fichier {kong_file}: {e}")
        return False

    # Vérifier et corriger la configuration des routes pour auth-v1-open
    auth_open_route_found = False
    for service in kong_config.get('services', []):
        if service.get('name') == 'auth-v1-open':
            auth_open_route_found = True
            # Vérifier si la route est correctement configurée
            for route in service.get('routes', []):
                if route.get('name') == 'auth-v1-open':
                    # Vérifier les chemins
                    paths = route.get('paths', [])
                    required_paths = ['/auth/v1/verify', '/auth/v1/signup', '/auth/v1/token']
                    for path in required_paths:
                        if path not in paths:
                            print_step(f"Ajout du chemin {path} à la route auth-v1-open")
                            paths.append(path)
                    break
            break

    if not auth_open_route_found:
        print_step("La route auth-v1-open n'a pas été trouvée, ajout...")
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

    # Écrire la configuration mise à jour dans le fichier kong.yml
    try:
        with open(kong_file, 'w') as f:
            yaml.dump(kong_config, f, default_flow_style=False)
        print_success(f"Fichier {kong_file} mis à jour avec succès")
    except Exception as e:
        print_error(f"Erreur lors de l'écriture du fichier {kong_file}: {e}")
        return False

    return True


def start_services():
    """Démarre tous les services nécessaires"""
    print_header("Démarrage des services")

    # Démarrer les services Supabase
    print_step("Démarrage des services Supabase...")
    supabase_cmd = "docker compose --env-file .env -f docker-compose.supabase.yml up -d"
    result = run_command(supabase_cmd)
    if result is None:
        return False

    # Attendre que les services démarrent
    print_step("Attente du démarrage des services...")
    time.sleep(10)

    # Démarrer le frontend
    print_step("Démarrage du frontend...")
    frontend_cmd = "docker compose -f docker-compose.frontend.yml up -d --build"
    result = run_command(frontend_cmd)
    if result is None:
        return False

    print_success("Tous les services ont été démarrés avec succès")
    return True


def check_services():
    """Vérifie que tous les services sont en cours d'exécution"""
    print_header("Vérification des services")

    # Vérifier les services Supabase
    print_step("Vérification des services Supabase...")
    supabase_services = ["postgres", "auth", "rest", "kong", "postgres-meta"]
    for service in supabase_services:
        result = run_command(f"docker ps | grep supabase-{service}")
        if result is None or f"supabase-{service}" not in result:
            print_error(f"Le service {service} n'est pas en cours d'exécution")
            return False

    # Vérifier le frontend
    print_step("Vérification du frontend...")
    result = run_command("docker ps | grep frontend")
    if result is None or "frontend" not in result:
        print_error("Le frontend n'est pas en cours d'exécution")
        return False

    print_success("Tous les services sont en cours d'exécution")
    return True


def check_database_initialized():
    """Vérifie si la base de données est déjà initialisée"""
    print_header("Vérification de l'initialisation de la base de données")

    # Vérifier si le conteneur postgres est en cours d'exécution
    result = run_command("docker ps | grep postgres")
    if result is None or "postgres" not in result:
        print_warning("Le conteneur postgres n'est pas en cours d'exécution, impossible de vérifier l'état de la base de données")
        return False

    # Vérifier si le schéma auth existe et contient des tables
    check_cmd = "docker exec postgres psql -U postgres -c \"SELECT COUNT(*) FROM pg_tables WHERE schemaname = 'auth';\" -t"
    result = run_command(check_cmd)

    if result is not None:
        try:
            table_count = int(result.strip())
            if table_count > 0:
                print_success("La base de données est déjà initialisée (schéma auth trouvé)")
                return True
            else:
                print_warning("Le schéma auth existe mais ne contient aucune table")
                return False
        except ValueError:
            print_warning("Impossible de déterminer l'état de la base de données")
            return False

    print_warning("La base de données ne semble pas être initialisée")
    return False


def main():
    """Fonction principale"""
    print_header("Script d'initialisation et de vérification de l'environnement")

    # 1. Vérifier Docker
    if not check_docker_running():
        return 1

    # 2. Vérifier/Configurer .env principal
    if not setup_env_file():
        return 1

    # 3. Configurer .env du frontend
    if not setup_frontend_env():
        return 1

    # 4. Configurer Kong (si nécessaire et fichier kong.yml existe)
    # Note: Cette étape modifie kong.yml, assurez-vous que c'est souhaité
    kong_file_path = Path(os.getcwd()) / 'kong.yml'
    if kong_file_path.exists():
        if not configure_kong():
            print_warning("La configuration de Kong a échoué ou a été ignorée.")
            # Ne pas retourner 1 ici, car ce n'est peut-être pas bloquant
    else:
        print_step("Fichier kong.yml non trouvé, étape de configuration Kong ignorée.")

    # 5. Démarrer les services (si pas déjà démarrés)
    # On suppose que l'utilisateur gère le démarrage via 'make start' ou 'docker compose up'
    # mais on peut vérifier si les services essentiels tournent.
    # print_step("Vérification du statut des services Docker...")
    # if not check_services(['db', 'kong', 'auth']): # Vérifie les services essentiels
    #    print_warning("Certains services essentiels ne sont pas démarrés. Essayez 'make start'.")
    #    return 1 # Ou continuer ?

    # Étapes supprimées car redondantes ou trop fragiles:
    # - Initialisation manuelle de la DB (automatique via entrypoint)
    # - Correction manuelle des permissions (gérée par script SQL)
    # - Mise à jour auto de docker-compose.supabase.yml (fragile)
    # - Mise à jour auto de Auth.tsx (fragile)

    print_header("Vérification terminée")
    print_success("L'environnement semble correctement configuré.")
    print_step("Vous pouvez maintenant utiliser 'make start' ou 'docker compose up' pour lancer les services.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
