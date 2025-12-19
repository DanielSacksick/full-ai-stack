#!/bin/bash

# =============================================================================
# SCRIPT DE RESTAURATION DE SAUVEGARDE - AI STACK
# =============================================================================
# Restaure une sauvegarde complète ou sélective
# =============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
BACKUP_BASE_DIR="/data/backups"

# Couleurs
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log() {
    local level="$1"
    shift
    local message="$*"
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    
    case "$level" in
        "INFO")  echo -e "${BLUE}[$timestamp] INFO:${NC} $message" ;;
        "WARN")  echo -e "${YELLOW}[$timestamp] WARN:${NC} $message" ;;
        "ERROR") echo -e "${RED}[$timestamp] ERROR:${NC} $message" ;;
        "SUCCESS") echo -e "${GREEN}[$timestamp] SUCCESS:${NC} $message" ;;
    esac
}

# Afficher l'aide
show_help() {
    cat << EOF
UTILISATION: $0 [OPTIONS] BACKUP_DIR

DESCRIPTION:
    Restaure une sauvegarde de l'AI Stack

OPTIONS:
    -h, --help              Afficher cette aide
    -l, --list              Lister les sauvegardes disponibles
    -d, --database-only     Restaurer seulement la base de données
    -v, --volumes-only      Restaurer seulement les volumes
    -c, --config-only       Restaurer seulement les configurations
    -f, --force             Forcer la restauration sans confirmation
    --dry-run              Simulation sans exécution

EXEMPLES:
    $0 --list
    $0 /data/backups/daily/backup_2025-10-22_02-00-01
    $0 --database-only /data/backups/latest
    $0 --force --volumes-only /data/backups/weekly/backup_2025-10-20_03-00-01

EOF
}

# Lister les sauvegardes disponibles
list_backups() {
    log "INFO" "Sauvegardes disponibles:"
    echo
    
    for type in daily weekly monthly; do
        echo "=== SAUVEGARDES $type ==="
        if [ -d "$BACKUP_BASE_DIR/$type" ]; then
            find "$BACKUP_BASE_DIR/$type" -name "backup_*" -type d | sort -r | head -5 | while read backup; do
                local size=$(du -sh "$backup" 2>/dev/null | cut -f1)
                local date=$(basename "$backup" | sed 's/backup_//' | tr '_' ' ')
                echo "  📁 $backup ($size) - $date"
            done
        else
            echo "  Aucune sauvegarde $type trouvée"
        fi
        echo
    done
    
    if [ -L "$BACKUP_BASE_DIR/latest" ]; then
        local latest=$(readlink "$BACKUP_BASE_DIR/latest")
        local size=$(du -sh "$latest" 2>/dev/null | cut -f1)
        echo "🔗 DERNIÈRE SAUVEGARDE: $latest ($size)"
    fi
}

# Vérifier la sauvegarde
verify_backup() {
    local backup_dir="$1"
    
    log "INFO" "Vérification de la sauvegarde: $backup_dir"
    
    if [ ! -d "$backup_dir" ]; then
        log "ERROR" "Répertoire de sauvegarde introuvable: $backup_dir"
        return 1
    fi
    
    # Vérifier les composants essentiels
    local components=()
    
    if ls "$backup_dir"/postgresql_*.sql.gz &>/dev/null; then
        components+=("✓ Base de données PostgreSQL")
    else
        components+=("✗ Base de données PostgreSQL MANQUANTE")
    fi
    
    if [ -d "$backup_dir/volumes" ]; then
        local volume_count=$(find "$backup_dir/volumes" -name "*.tar.gz" | wc -l)
        components+=("✓ Volumes Docker ($volume_count fichiers)")
    else
        components+=("✗ Volumes Docker MANQUANTS")
    fi
    
    if ls "$backup_dir"/configurations_*.tar.gz &>/dev/null; then
        components+=("✓ Configurations")
    else
        components+=("✗ Configurations MANQUANTES")
    fi
    
    echo "CONTENU DE LA SAUVEGARDE:"
    printf '%s\n' "${components[@]}"
    echo
    
    # Vérifier l'intégrité des fichiers
    local errors=0
    for file in "$backup_dir"/*.gz "$backup_dir"/volumes/*.tar.gz; do
        if [ -f "$file" ]; then
            if [[ "$file" == *.sql.gz ]]; then
                if ! gunzip -t "$file" 2>/dev/null; then
                    log "ERROR" "Fichier SQL corrompu: $(basename "$file")"
                    ((errors++))
                fi
            elif [[ "$file" == *.tar.gz ]]; then
                if ! tar -tzf "$file" >/dev/null 2>&1; then
                    log "ERROR" "Archive corrompue: $(basename "$file")"
                    ((errors++))
                fi
            fi
        fi
    done
    
    if [ $errors -eq 0 ]; then
        log "SUCCESS" "Intégrité de la sauvegarde vérifiée"
        return 0
    else
        log "ERROR" "$errors erreur(s) d'intégrité détectée(s)"
        return 1
    fi
}

# Confirmer la restauration
confirm_restore() {
    local backup_dir="$1"
    local restore_type="$2"
    
    if [ "$FORCE_RESTORE" = true ]; then
        return 0
    fi
    
    echo
    log "WARN" "⚠️  ATTENTION: Cette opération va remplacer les données actuelles!"
    echo "Sauvegarde source: $backup_dir"
    echo "Type de restauration: $restore_type"
    echo
    read -p "Êtes-vous sûr de vouloir continuer? (tapez 'OUI' pour confirmer): " confirmation
    
    if [ "$confirmation" != "OUI" ]; then
        log "INFO" "Restauration annulée par l'utilisateur"
        exit 0
    fi
}

# Restaurer PostgreSQL
restore_postgresql() {
    local backup_dir="$1"
    
    log "INFO" "Restauration de la base de données PostgreSQL..."
    
    local db_backup=$(find "$backup_dir" -name "postgresql_*.sql.gz" | head -1)
    if [ -z "$db_backup" ]; then
        log "ERROR" "Sauvegarde PostgreSQL introuvable"
        return 1
    fi
    
    # Vérifier que PostgreSQL est en cours d'exécution
    if ! docker ps --format "table {{.Names}}" | grep -q "postgres"; then
        log "ERROR" "Le conteneur PostgreSQL n'est pas en cours d'exécution"
        log "INFO" "Démarrage de PostgreSQL..."
        cd "$PROJECT_DIR"
        make start-db || {
            log "ERROR" "Impossible de démarrer PostgreSQL"
            return 1
        }
        sleep 10
    fi
    
    # Créer une sauvegarde de sécurité avant restauration
    local safety_backup="/tmp/postgres_safety_backup_$(date +%Y%m%d_%H%M%S).sql.gz"
    log "INFO" "Création d'une sauvegarde de sécurité..."
    docker exec postgres pg_dumpall -U postgres | gzip > "$safety_backup"
    log "INFO" "Sauvegarde de sécurité: $safety_backup"
    
    # Restauration
    log "INFO" "Restauration en cours..."
    if gunzip -c "$db_backup" | docker exec -i postgres psql -U postgres; then
        log "SUCCESS" "Base de données restaurée avec succès"
        rm -f "$safety_backup"
    else
        log "ERROR" "Échec de la restauration de la base de données"
        log "INFO" "Sauvegarde de sécurité conservée: $safety_backup"
        return 1
    fi
}

# Restaurer les volumes
restore_volumes() {
    local backup_dir="$1"
    
    log "INFO" "Restauration des volumes Docker..."
    
    if [ ! -d "$backup_dir/volumes" ]; then
        log "ERROR" "Répertoire des volumes introuvable"
        return 1
    fi
    
    # Arrêter les services pour éviter les conflits
    log "INFO" "Arrêt des services..."
    cd "$PROJECT_DIR"
    make down || true
    
    # Restaurer chaque volume
    for volume_backup in "$backup_dir/volumes"/*.tar.gz; do
        if [ -f "$volume_backup" ]; then
            local volume_name=$(basename "$volume_backup" .tar.gz | sed 's/_[0-9-]*$//')
            log "INFO" "Restauration du volume: $volume_name"
            
            # Supprimer l'ancien volume s'il existe
            docker volume rm "$volume_name" 2>/dev/null || true
            
            # Créer le nouveau volume
            docker volume create "$volume_name"
            
            # Restaurer le contenu
            if docker run --rm \
                -v "$volume_name":/target \
                -v "$backup_dir/volumes":/backup:ro \
                alpine sh -c "cd /target && tar xzf /backup/$(basename "$volume_backup")"; then
                log "SUCCESS" "Volume $volume_name restauré"
            else
                log "ERROR" "Échec de la restauration du volume $volume_name"
            fi
        fi
    done
}

# Restaurer les configurations
restore_configurations() {
    local backup_dir="$1"
    
    log "INFO" "Restauration des configurations..."
    
    local config_backup=$(find "$backup_dir" -name "configurations_*.tar.gz" | head -1)
    if [ -z "$config_backup" ]; then
        log "ERROR" "Sauvegarde des configurations introuvable"
        return 1
    fi
    
    # Créer une sauvegarde des configurations actuelles
    local current_config_backup="/tmp/current_config_backup_$(date +%Y%m%d_%H%M%S).tar.gz"
    tar czf "$current_config_backup" -C "$PROJECT_DIR" \
        .env docker-compose.yml Caddyfile 2>/dev/null || true
    log "INFO" "Sauvegarde des configurations actuelles: $current_config_backup"
    
    # Restaurer les configurations
    if tar xzf "$config_backup" -C "$PROJECT_DIR"; then
        log "SUCCESS" "Configurations restaurées"
    else
        log "ERROR" "Échec de la restauration des configurations"
        return 1
    fi
}

# Fonction principale de restauration
perform_restore() {
    local backup_dir="$1"
    local restore_type="$2"
    
    log "INFO" "=== DÉBUT DE LA RESTAURATION ==="
    log "INFO" "Source: $backup_dir"
    log "INFO" "Type: $restore_type"
    
    case "$restore_type" in
        "full")
            restore_postgresql "$backup_dir"
            restore_volumes "$backup_dir"
            restore_configurations "$backup_dir"
            ;;
        "database")
            restore_postgresql "$backup_dir"
            ;;
        "volumes")
            restore_volumes "$backup_dir"
            ;;
        "config")
            restore_configurations "$backup_dir"
            ;;
    esac
    
    log "SUCCESS" "=== RESTAURATION TERMINÉE ==="
    
    if [ "$restore_type" != "database" ]; then
        log "INFO" "Redémarrage des services..."
        cd "$PROJECT_DIR"
        make up
    fi
}

# Variables par défaut
RESTORE_TYPE="full"
FORCE_RESTORE=false
DRY_RUN=false

# Parsing des arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        -h|--help)
            show_help
            exit 0
            ;;
        -l|--list)
            list_backups
            exit 0
            ;;
        -d|--database-only)
            RESTORE_TYPE="database"
            shift
            ;;
        -v|--volumes-only)
            RESTORE_TYPE="volumes"
            shift
            ;;
        -c|--config-only)
            RESTORE_TYPE="config"
            shift
            ;;
        -f|--force)
            FORCE_RESTORE=true
            shift
            ;;
        --dry-run)
            DRY_RUN=true
            shift
            ;;
        -*)
            log "ERROR" "Option inconnue: $1"
            show_help
            exit 1
            ;;
        *)
            BACKUP_DIR="$1"
            shift
            ;;
    esac
done

# Vérifier les arguments
if [ -z "${BACKUP_DIR:-}" ]; then
    log "ERROR" "Répertoire de sauvegarde requis"
    show_help
    exit 1
fi

# Résoudre le chemin de la sauvegarde
if [ "$BACKUP_DIR" = "latest" ]; then
    BACKUP_DIR="$BACKUP_BASE_DIR/latest"
elif [[ "$BACKUP_DIR" != /* ]]; then
    BACKUP_DIR="$BACKUP_BASE_DIR/$BACKUP_DIR"
fi

# Exécution principale
if [ "$DRY_RUN" = true ]; then
    log "INFO" "=== MODE SIMULATION ==="
    verify_backup "$BACKUP_DIR"
    log "INFO" "Simulation terminée (aucune modification effectuée)"
else
    verify_backup "$BACKUP_DIR"
    confirm_restore "$BACKUP_DIR" "$RESTORE_TYPE"
    perform_restore "$BACKUP_DIR" "$RESTORE_TYPE"
fi
