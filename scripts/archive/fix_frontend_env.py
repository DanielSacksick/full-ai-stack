#!/usr/bin/env python3

"""
Script pour vérifier et corriger les variables d'environnement du frontend
"""

import os
import subprocess
import sys
import re

def run_command(command):
    """Exécute une commande shell et retourne le résultat"""
    try:
        result = subprocess.run(command, shell=True, check=True, capture_output=True, text=True)
        return result.stdout
    except subprocess.CalledProcessError as e:
        print(f"Erreur lors de l'exécution de la commande: {e}")
        print(f"Sortie d'erreur: {e.stderr}")
        return None

def fix_frontend_env():
    """Vérifie et corrige les variables d'environnement du frontend"""
    print("Vérification et correction des variables d'environnement du frontend...")
    
    # 1. Vérifier si le fichier .env existe dans le dossier frontend
    frontend_env_path = os.path.join(os.getcwd(), 'frontend', '.env')
    if not os.path.exists(frontend_env_path):
        print(f"Le fichier {frontend_env_path} n'existe pas, création...")
        
        # Récupérer les valeurs de ANON_KEY et JWT_SECRET depuis le fichier .env principal
        env_content = ""
        try:
            with open(os.path.join(os.getcwd(), '.env'), 'r') as f:
                env_content = f.read()
        except Exception as e:
            print(f"Erreur lors de la lecture du fichier .env principal: {e}")
            return False
        
        # Extraire les valeurs avec regex
        anon_key_match = re.search(r'ANON_KEY=([^\n]+)', env_content)
        jwt_secret_match = re.search(r'JWT_SECRET=([^\n]+)', env_content)
        
        anon_key = anon_key_match.group(1) if anon_key_match else ""
        jwt_secret = jwt_secret_match.group(1) if jwt_secret_match else ""
        
        if not anon_key:
            print("Impossible de trouver ANON_KEY dans le fichier .env principal")
            return False
        
        # Créer le fichier .env dans le dossier frontend
        frontend_env_content = f"""VITE_SUPABASE_API_URL=http://localhost:8000
VITE_ANON_KEY={anon_key}
"""
        
        try:
            with open(frontend_env_path, 'w') as f:
                f.write(frontend_env_content)
            print(f"Fichier {frontend_env_path} créé avec succès")
        except Exception as e:
            print(f"Erreur lors de la création du fichier {frontend_env_path}: {e}")
            return False
    else:
        print(f"Le fichier {frontend_env_path} existe déjà")
        # Vérifier si les variables nécessaires sont présentes
        try:
            with open(frontend_env_path, 'r') as f:
                frontend_env_content = f.read()
                
            if 'VITE_SUPABASE_API_URL' not in frontend_env_content:
                print("VITE_SUPABASE_API_URL manquant dans le fichier .env du frontend")
                return False
                
            if 'VITE_ANON_KEY' not in frontend_env_content:
                print("VITE_ANON_KEY manquant dans le fichier .env du frontend")
                return False
                
            print("Les variables d'environnement nécessaires sont présentes dans le fichier .env du frontend")
        except Exception as e:
            print(f"Erreur lors de la lecture du fichier {frontend_env_path}: {e}")
            return False
    
    # 2. Reconstruire et redémarrer le conteneur frontend
    print("Reconstruction et redémarrage du conteneur frontend...")
    rebuild_cmd = "docker compose -f docker-compose.frontend.yml up -d --build"
    result = run_command(rebuild_cmd)
    if result is None:
        return False
    
    print("Le conteneur frontend a été reconstruit et redémarré avec succès")
    return True

if __name__ == "__main__":
    if fix_frontend_env():
        print("Correction des variables d'environnement du frontend terminée avec succès")
        sys.exit(0)
    else:
        print("Échec de la correction des variables d'environnement du frontend")
        sys.exit(1)
