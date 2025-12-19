#!/usr/bin/env python3

import yaml
import sys

# Charger le fichier YAML
with open('docker-compose.supabase.yml.bak', 'r') as file:
    try:
        data = yaml.safe_load(file)
    except yaml.YAMLError as e:
        print(f"Erreur lors de la lecture du YAML: {e}")
        sys.exit(1)

# Parcourir tous les services et modifier leurs du00e9pendances sur analytics
for service_name, service in data['services'].items():
    if 'depends_on' in service and 'analytics' in service['depends_on']:
        # Supprimer la du00e9pendance sur analytics
        del service['depends_on']['analytics']
        
        # Si le service n'a pas de du00e9pendance sur db, en ajouter une
        if 'db' not in service['depends_on']:
            service['depends_on']['db'] = {'condition': 'service_healthy'}

# u00c9crire le fichier YAML modifiu00e9
with open('docker-compose.supabase.yml', 'w') as file:
    yaml.dump(data, file, default_flow_style=False, sort_keys=False)

print("Du00e9pendances sur analytics supprimu00e9es avec succu00e8s.")
