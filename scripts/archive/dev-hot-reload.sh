#!/bin/bash

# Script pour lancer l'environnement de développement avec hot-reload
# Auteur: Cascade AI
# Date: 12/04/2025

# Couleurs pour les messages
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Répertoire du projet
PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_DIR"

# Fonction pour afficher les messages
log() {
  echo -e "${BLUE}[$(date +'%H:%M:%S')]${NC} $1"
}

error() {
  echo -e "${RED}[ERREUR]${NC} $1"
}

success() {
  echo -e "${GREEN}[SUCCÈS]${NC} $1"
}

warning() {
  echo -e "${YELLOW}[ATTENTION]${NC} $1"
}


# Vérifier si le réseau interne existe
if ! docker network inspect internal > /dev/null 2>&1; then
  log "Création du réseau Docker 'internal'..."
  docker network create internal
  success "Réseau 'internal' créé avec succès."
fi

# Vérifier si le fichier .env existe
if [ ! -f .env ]; then
  error "Le fichier .env n'existe pas. Veuillez exécuter ./generate-env.sh pour le créer."
  exit 1
fi

# Arrêter les services en cours d'exécution
log "Arrêt des services en cours d'exécution..."
docker-compose down

# Démarrer les services avec la configuration de développement
log "Démarrage des services en mode développement avec hot-reload..."
docker-compose -f docker-compose.yml -f docker-compose.dev.yml up -d

# Vérifier si les services sont en cours d'exécution
if [ $? -eq 0 ]; then
  success "Services démarrés avec succès en mode développement!"
  log "Moniteur de développement disponible sur http://localhost:61208"
  log "Visualiseur de logs disponible sur http://localhost:8888"
  
  # Afficher les services disponibles
  echo ""
  log "Services disponibles:"
  echo "- n8n: http://localhost:8001"
  echo "- OpenWebUI: http://localhost:8002"
  echo "- Flowise: http://localhost:8003"
  echo "- Ollama API: http://localhost:8004"
  echo "- Supabase REST: http://localhost:8005"
  echo "- Supabase Studio: http://localhost:3002"
  echo "- SearXNG: http://localhost:8006"

  echo ""
  
  # Instructions pour le hot-reload
  log "Hot-reload activé pour les services suivants:"
  echo "- n8n: Les workflows sont automatiquement rechargés"
  echo "- Flowise: Les flows et composants sont automatiquement rechargés"

  echo ""
  
  warning "Pour voir les logs en temps réel: docker-compose -f docker-compose.yml -f docker-compose.dev.yml logs -f [service]"
  warning "Pour arrêter les services: ./scripts/dev-hot-reload.sh stop"
else
  error "Erreur lors du démarrage des services. Veuillez vérifier les logs Docker."
  exit 1
fi

# Gestion des arguments
if [ "$1" == "stop" ]; then
  log "Arrêt des services de développement..."
  docker-compose -f docker-compose.yml -f docker-compose.dev.yml down
  success "Services arrêtés avec succès."
  exit 0
fi

# Afficher les logs si demandé
if [ "$1" == "logs" ]; then
  service="$2"
  if [ -z "$service" ]; then
    docker-compose -f docker-compose.yml -f docker-compose.dev.yml logs -f
  else
    docker-compose -f docker-compose.yml -f docker-compose.dev.yml logs -f "$service"
  fi
  exit 0
fi
