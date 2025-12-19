#!/usr/bin/env python3

"""
Script pour corriger directement le problu00e8me de vu00e9rification en modifiant le comportement du frontend
"""

import os
import subprocess
import sys
import yaml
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

def fix_auth_direct():
    """Corrige directement le problu00e8me de vu00e9rification en modifiant le comportement du frontend"""
    print("Correction directe du problu00e8me de vu00e9rification...")
    
    # 1. Modifier le fichier Auth.tsx pour contourner complu00e8tement le processus de vu00e9rification
    auth_file = os.path.join(os.getcwd(), 'frontend', 'src', 'pages', 'Auth.tsx')
    try:
        with open(auth_file, 'r') as f:
            auth_content = f.read()
    except Exception as e:
        print(f"Erreur lors de la lecture du fichier {auth_file}: {e}")
        return False
    
    # Remplacer complu00e8tement la fonction handleAuth pour contourner le processus de vu00e9rification
    if 'const handleAuth = async (e: React.FormEvent) => {' in auth_content:
        # Trouver le du00e9but et la fin de la fonction handleAuth
        start_idx = auth_content.find('const handleAuth = async (e: React.FormEvent) => {')
        end_idx = auth_content.find('  };', start_idx)
        if end_idx > start_idx:
            # Remplacer la fonction handleAuth par une version simplifiu00e9e
            new_handle_auth = '''  const handleAuth = async (e: React.FormEvent) => {
    e.preventDefault();
    setIsLoading(true);

    try {
      if (isLogin) {
        // Connexion normale
        const { error } = await supabase.auth.signInWithPassword({
          email,
          password,
        });

        if (error) throw error;
        toast({
          title: 
