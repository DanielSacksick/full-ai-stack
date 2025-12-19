#!/bin/bash

# =============================================================================
# SCRIPT DE SAUVEGARDE ROBUSTE - AI STACK
# =============================================================================
# Sauvegarde complète : PostgreSQL + Volumes Docker + Configurations
# Avec rotation automatique, vérification d'intégrité et notifications
# =============================================================================

set -euo pipefail

# Configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
BACKUP_BASE_DIR="/data/backups"
TIMESTAMP=$(date +%Y-%m-%d_%H-%M-%S)
DATE_ONLY=$(date +%Y-%m-%d)
LOG_FILE="$BACKUP_BASE_DIR/logs/backup_$TIMESTAMP.log"

# Charger les variables d'environnement
cd "$PROJECT_DIR"
set -o allexport
source .env 2>/dev/null || { echo "ERREUR: Fichier .env introuvable"; exit 1; }
set +o allexport

# Couleurs pour les logs
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Configuration des sauvegardes
RETENTION_DAYS=30
MAX_BACKUP_SIZE_GB=50
VOLUMES_TO_BACKUP=(
    "local-package-v3_postgres-data"
    "local-package-v3_n8n_storage"
    "local-package-v3_open-webui"
    "local-package-v3_qdrant_storage"
    "local-package-v3_metabase_data"
    "local-package-v3_ollama_storage"
    "local-package-v3_caddy-data"
    "local-package-v3_caddy-config"
    "local-package-v3_valkey-data"
    "local-package-v3_odoo-data"
    "local-package-v3_neo4j_data"
    "local-package-v3_keila_data"
    "local-package-v3_supabase-storage"
)

# Fonction de logging
log() {
    local level="$1"
    shift
    local message="$*"
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    
    case "$level" in
        "INFO")  echo -e "${BLUE}[$timestamp] INFO:${NC} $message" | tee -a "$LOG_FILE" ;;
        "WARN")  echo -e "${YELLOW}[$timestamp] WARN:${NC} $message" | tee -a "$LOG_FILE" ;;
        "ERROR") echo -e "${RED}[$timestamp] ERROR:${NC} $message" | tee -a "$LOG_FILE" ;;
        "SUCCESS") echo -e "${GREEN}[$timestamp] SUCCESS:${NC} $message" | tee -a "$LOG_FILE" ;;
    esac
}

# Fonction de nettoyage en cas d'erreur
cleanup() {
    local exit_code=$?
    if [ $exit_code -ne 0 ]; then
        log "ERROR" "Script interrompu avec le code $exit_code"
        log "ERROR" "Nettoyage des fichiers temporaires..."
        rm -rf "$BACKUP_DIR/temp_*" 2>/dev/null || true
    fi
    exit $exit_code
}

trap cleanup EXIT

# Vérification des prérequis
check_prerequisites() {
    log "INFO" "Vérification des prérequis..."
    
    # Vérifier Docker
    if ! command -v docker &> /dev/null; then
        log "ERROR" "Docker n'est pas installé"
        exit 1
    fi
    
    # Vérifier que les conteneurs sont en cours d'exécution
    if ! docker ps --format "table {{.Names}}" | grep -q "postgres"; then
        log "ERROR" "Le conteneur PostgreSQL n'est pas en cours d'exécution"
        exit 1
    fi
    
    # Vérifier l'espace disque
    local available_space=$(df "$BACKUP_BASE_DIR" | awk 'NR==2 {print int($4/1024/1024)}')
    if [ "$available_space" -lt "$MAX_BACKUP_SIZE_GB" ]; then
        log "WARN" "Espace disque faible: ${available_space}GB disponible"
    fi
    
    log "SUCCESS" "Prérequis validés"
}

# Création des répertoires de sauvegarde
setup_backup_directories() {
    local dirs=(
        "$BACKUP_BASE_DIR"
        "$BACKUP_BASE_DIR/daily"
        "$BACKUP_BASE_DIR/weekly"
        "$BACKUP_BASE_DIR/monthly"
        "$BACKUP_BASE_DIR/logs"
        "$BACKUP_BASE_DIR/temp"
    )
    
    for dir in "${dirs[@]}"; do
        mkdir -p "$dir"
    done
    
    log "INFO" "Répertoires de sauvegarde créés"
}

# Sauvegarde PostgreSQL
backup_postgresql() {
    log "INFO" "Début de la sauvegarde PostgreSQL..."
    
    local db_backup_file="$BACKUP_DIR/postgresql_$TIMESTAMP.sql"
    local db_backup_compressed="$db_backup_file.gz"
    
    # Sauvegarde complète
    if docker exec postgres pg_dumpall -U "$POSTGRES_USER" | gzip > "$db_backup_compressed"; then
        log "SUCCESS" "Sauvegarde PostgreSQL réussie: $(basename "$db_backup_compressed")"
        
        # Vérification de l'intégrité
        if gunzip -t "$db_backup_compressed" 2>/dev/null; then
            log "SUCCESS" "Intégrité de la sauvegarde PostgreSQL vérifiée"
        else
            log "ERROR" "Corruption détectée dans la sauvegarde PostgreSQL"
            rm -f "$db_backup_compressed"
            return 1
        fi
    else
        log "ERROR" "Échec de la sauvegarde PostgreSQL"
        return 1
    fi
}

# Sauvegarde des volumes Docker
backup_volumes() {
    log "INFO" "Début de la sauvegarde des volumes Docker..."
    
    local volumes_backup_dir="$BACKUP_DIR/volumes"
    mkdir -p "$volumes_backup_dir"
    
    for volume in "${VOLUMES_TO_BACKUP[@]}"; do
        if docker volume inspect "$volume" &>/dev/null; then
            log "INFO" "Sauvegarde du volume: $volume"
            
            local volume_backup="$volumes_backup_dir/${volume}_$TIMESTAMP.tar.gz"
            
            if docker run --rm \
                -v "$volume":/source:ro \
                -v "$volumes_backup_dir":/backup \
                alpine tar czf "/backup/$(basename "$volume_backup")" -C /source .; then
                log "SUCCESS" "Volume $volume sauvegardé"
            else
                log "ERROR" "Échec de la sauvegarde du volume $volume"
            fi
        else
            log "WARN" "Volume $volume introuvable"
        fi
    done
}

# Sauvegarde des configurations
backup_configurations() {
    log "INFO" "Sauvegarde des configurations..."
    
    local config_backup="$BACKUP_DIR/configurations_$TIMESTAMP.tar.gz"
    
    tar czf "$config_backup" \
        -C "$PROJECT_DIR" \
        .env \
        docker-compose.yml \
        docker-compose.supabase.yml \
        Caddyfile \
        kong.yml \
        Makefile \
        scripts/ \
        setup/ \
        --exclude='scripts/logs' \
        --exclude='backups' 2>/dev/null || true
    
    if [ -f "$config_backup" ]; then
        log "SUCCESS" "Configurations sauvegardées"
    else
        log "ERROR" "Échec de la sauvegarde des configurations"
    fi
}

# Création d'un résumé de sauvegarde
create_backup_summary() {
    local summary_file="$BACKUP_DIR/backup_summary_$TIMESTAMP.txt"
    
    cat > "$summary_file" << EOF
=== RÉSUMÉ DE SAUVEGARDE ===
Date: $(date)
Timestamp: $TIMESTAMP
Répertoire: $BACKUP_DIR

=== CONTENU ===
$(ls -lh "$BACKUP_DIR")

=== VOLUMES SAUVEGARDÉS ===
$(for vol in "${VOLUMES_TO_BACKUP[@]}"; do
    if docker volume inspect "$vol" &>/dev/null; then
        echo "✓ $vol"
    else
        echo "✗ $vol (introuvable)"
    fi
done)

=== TAILLE TOTALE ===
$(du -sh "$BACKUP_DIR" | cut -f1)

=== VÉRIFICATIONS ===
PostgreSQL: $([ -f "$BACKUP_DIR"/postgresql_*.sql.gz ] && echo "✓" || echo "✗")
Volumes: $([ -d "$BACKUP_DIR/volumes" ] && echo "✓" || echo "✗")
Configurations: $([ -f "$BACKUP_DIR"/configurations_*.tar.gz ] && echo "✓" || echo "✗")
EOF

    log "INFO" "Résumé de sauvegarde créé: $(basename "$summary_file")"
}

# Rotation des sauvegardes
rotate_backups() {
    log "INFO" "Rotation des anciennes sauvegardes..."
    
    # Supprimer les sauvegardes de plus de RETENTION_DAYS jours
    find "$BACKUP_BASE_DIR" -name "backup_*" -type d -mtime +$RETENTION_DAYS -exec rm -rf {} + 2>/dev/null || true
    
    # Garder seulement les 7 dernières sauvegardes quotidiennes
    ls -t "$BACKUP_BASE_DIR"/daily/backup_* 2>/dev/null | tail -n +8 | xargs rm -rf 2>/dev/null || true
    
    log "INFO" "Rotation terminée"
}

# Vérification de l'intégrité des sauvegardes
verify_backup_integrity() {
    log "INFO" "Vérification de l'intégrité des sauvegardes..."
    
    local errors=0
    
    # Vérifier les fichiers compressés
    for file in "$BACKUP_DIR"/*.gz; do
        if [ -f "$file" ]; then
            if ! gunzip -t "$file" 2>/dev/null; then
                log "ERROR" "Fichier corrompu: $(basename "$file")"
                ((errors++))
            fi
        fi
    done
    
    # Vérifier les archives tar
    for file in "$BACKUP_DIR"/*.tar.gz "$BACKUP_DIR"/volumes/*.tar.gz; do
        if [ -f "$file" ]; then
            if ! tar -tzf "$file" >/dev/null 2>&1; then
                log "ERROR" "Archive corrompue: $(basename "$file")"
                ((errors++))
            fi
        fi
    done
    
    if [ $errors -eq 0 ]; then
        log "SUCCESS" "Toutes les sauvegardes sont intègres"
    else
        log "ERROR" "$errors erreur(s) d'intégrité détectée(s)"
        return 1
    fi
}

# Fonction principale
main() {
    local backup_type="${1:-daily}"
    BACKUP_DIR="$BACKUP_BASE_DIR/$backup_type/backup_$TIMESTAMP"
    
    log "INFO" "=== DÉBUT DE LA SAUVEGARDE $backup_type ==="
    log "INFO" "Répertoire de sauvegarde: $BACKUP_DIR"
    
    # Initialisation
    check_prerequisites
    setup_backup_directories
    mkdir -p "$BACKUP_DIR"
    
    # Sauvegardes
    backup_postgresql
    backup_volumes
    backup_configurations
    
    # Finalisation
    create_backup_summary
    verify_backup_integrity
    rotate_backups
    
    # Statistiques finales
    local backup_size=$(du -sh "$BACKUP_DIR" | cut -f1)
    local end_time=$(date)
    
    log "SUCCESS" "=== SAUVEGARDE TERMINÉE ==="
    log "INFO" "Taille: $backup_size"
    log "INFO" "Fin: $end_time"
    log "INFO" "Logs: $LOG_FILE"
    
    # Créer un lien vers la dernière sauvegarde
    ln -sfn "$BACKUP_DIR" "$BACKUP_BASE_DIR/latest"
}

# Exécution
main "$@"
