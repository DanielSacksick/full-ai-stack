#!/usr/bin/env python3

"""
Script pour vérifier et corriger le fichier kong.yml
"""

import os
import yaml
import sys

def fix_kong_yaml():
    """Vérifie et corrige le fichier kong.yml"""
    kong_file = os.path.join(os.getcwd(), 'kong.yml')
    
    try:
        # Lire le contenu du fichier
        with open(kong_file, 'r', encoding='utf-8') as f:
            content = f.read()
        
        # Essayer de charger le YAML pour vérifier s'il est valide
        try:
            yaml_content = yaml.safe_load(content)
            print("Format YAML valide.")
            
            # Vérifier si _format_version est une chaîne
            if '_format_version' in yaml_content:
                if not isinstance(yaml_content['_format_version'], str):
                    print(f"_format_version n'est pas une chaîne: {type(yaml_content['_format_version'])}")
                    yaml_content['_format_version'] = str(yaml_content['_format_version'])
                    print("Correction de _format_version en chaîne.")
                else:
                    print(f"_format_version est déjà une chaîne: {yaml_content['_format_version']}")
            else:
                print("_format_version n'existe pas dans le fichier.")
                yaml_content['_format_version'] = "2.1"
                print("Ajout de _format_version: \"2.1\"")
            
            # Écrire le contenu corrigé
            with open(kong_file, 'w', encoding='utf-8') as f:
                yaml.dump(yaml_content, f, default_flow_style=False)
            
            print(f"Fichier {kong_file} mis à jour avec succès.")
            
        except yaml.YAMLError as e:
            print(f"Erreur de parsing YAML: {e}")
            
            # Essayer de corriger manuellement le fichier
            print("Tentative de correction manuelle...")
            
            # Remplacer la première ligne par _format_version: "2.1"
            lines = content.split('\n')
            if lines and lines[0].startswith('_format_version:'):
                lines[0] = '_format_version: "2.1"'
            else:
                lines.insert(0, '_format_version: "2.1"')
            
            # Écrire le contenu corrigé
            with open(kong_file, 'w', encoding='utf-8') as f:
                f.write('\n'.join(lines))
            
            print(f"Fichier {kong_file} corrigé manuellement.")
    
    except Exception as e:
        print(f"Erreur lors de la manipulation du fichier: {e}")
        return False
    
    return True

if __name__ == "__main__":
    if fix_kong_yaml():
        print("Correction de kong.yml terminée avec succès.")
        sys.exit(0)
    else:
        print("Échec de la correction de kong.yml.")
        sys.exit(1)
