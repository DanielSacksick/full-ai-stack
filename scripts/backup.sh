#!/bin/bash

# Charger les variables d'environnement depuis le fichier .env
set -o allexport
source .env
set +o allexport

# Définir le nom du conteneur et le dossier de sauvegarde
CONTAINER_NAME="postgres"
BACKUP_DIR="./backups"

# Créer le dossier de sauvegarde s'il n'existe pas
mkdir -p $BACKUP_DIR

# Générer un nom de fichier de sauvegarde avec timestamp
TIMESTAMP=$(date +%Y-%m-%d_%H-%M-%S)
BACKUP_FILE="$BACKUP_DIR/backup-$TIMESTAMP.sql"

# Exécuter la commande pg_dumpall à l'intérieur du conteneur
echo "Démarrage de la sauvegarde de la base de données..."
docker exec -t $CONTAINER_NAME pg_dumpall -U "$POSTGRES_USER" > "$BACKUP_FILE"

# Vérifier si la sauvegarde a réussi
if [ $? -eq 0 ]; then
  echo "Sauvegarde réussie ! Fichier créé : $BACKUP_FILE"
else
  echo "ERREUR : La sauvegarde a échoué."
  rm "$BACKUP_FILE" # Supprimer le fichier potentiellement vide ou corrompu
  exit 1
fi

# Optionnel : compresser le fichier de sauvegarde
# echo "Compression de la sauvegarde..."
# gzip "$BACKUP_FILE"

# if [ $? -eq 0 ]; then
#   echo "Compression réussie ! Fichier : $BACKUP_FILE.gz"
# else
#   echo "ERREUR : La compression a échoué."
# fi

echo "Opération terminée."
