#!/bin/bash

# =============================================================================
# CONFIGURATION DES SAUVEGARDES AUTOMATIQUES
# =============================================================================
# Configure les tâches cron pour les sauvegardes automatiques
# =============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
BACKUP_SCRIPT="$SCRIPT_DIR/backup-enhanced.sh"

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
    
    case "$level" in
        "INFO")  echo -e "${BLUE}[INFO]${NC} $message" ;;
        "WARN")  echo -e "${YELLOW}[WARN]${NC} $message" ;;
        "ERROR") echo -e "${RED}[ERROR]${NC} $message" ;;
        "SUCCESS") echo -e "${GREEN}[SUCCESS]${NC} $message" ;;
    esac
}

# Vérification des prérequis
check_prerequisites() {
    log "INFO" "Vérification des prérequis..."
    
    if [ "$EUID" -ne 0 ]; then
        log "ERROR" "Ce script doit être exécuté en tant que root (sudo)"
        exit 1
    fi
    
    if [ ! -f "$BACKUP_SCRIPT" ]; then
        log "ERROR" "Script de sauvegarde introuvable: $BACKUP_SCRIPT"
        exit 1
    fi
    
    # Rendre le script de sauvegarde exécutable
    chmod +x "$BACKUP_SCRIPT"
    
    log "SUCCESS" "Prérequis validés"
}

# Configuration des tâches cron
setup_cron_jobs() {
    log "INFO" "Configuration des tâches cron..."
    
    # Créer un fichier temporaire pour les nouvelles tâches cron
    local temp_cron=$(mktemp)
    
    # Sauvegarder les tâches cron existantes (sans les anciennes sauvegardes AI Stack)
    crontab -l 2>/dev/null | grep -v "# AI Stack Backup" > "$temp_cron" || true
    
    # Ajouter les nouvelles tâches de sauvegarde
    cat >> "$temp_cron" << EOF

# AI Stack Backup - Sauvegardes automatiques
# Sauvegarde quotidienne à 2h00 du matin
0 2 * * * cd $PROJECT_DIR && $BACKUP_SCRIPT daily >> /data/backups/logs/cron.log 2>&1

# Sauvegarde hebdomadaire le dimanche à 3h00
0 3 * * 0 cd $PROJECT_DIR && $BACKUP_SCRIPT weekly >> /data/backups/logs/cron.log 2>&1

# Sauvegarde mensuelle le 1er de chaque mois à 4h00
0 4 1 * * cd $PROJECT_DIR && $BACKUP_SCRIPT monthly >> /data/backups/logs/cron.log 2>&1

# Vérification de l'espace disque quotidienne à 1h00
0 1 * * * df -h /data | awk 'NR==2 {if(int(\$5) > 80) print "ALERTE: Espace disque faible sur /data: " \$5 " utilisé"}' | logger -t "disk-check"

EOF
    
    # Installer les nouvelles tâches cron
    crontab "$temp_cron"
    rm "$temp_cron"
    
    log "SUCCESS" "Tâches cron configurées"
}

# Configuration des répertoires et permissions
setup_directories() {
    log "INFO" "Configuration des répertoires de sauvegarde..."
    
    # Créer les répertoires nécessaires
    mkdir -p /data/backups/{daily,weekly,monthly,logs,temp}
    
    # Définir les permissions appropriées
    chown -R ubuntu:ubuntu /data/backups
    chmod -R 750 /data/backups
    
    # Créer un fichier de configuration
    cat > /data/backups/backup-config.conf << EOF
# Configuration des sauvegardes AI Stack
BACKUP_RETENTION_DAYS=30
BACKUP_MAX_SIZE_GB=50
BACKUP_NOTIFICATION_EMAIL=""
BACKUP_COMPRESSION=true
BACKUP_VERIFICATION=true

# Dernière mise à jour: $(date)
EOF
    
    log "SUCCESS" "Répertoires configurés"
}

# Configuration du monitoring
setup_monitoring() {
    log "INFO" "Configuration du monitoring des sauvegardes..."
    
    # Script de vérification de la santé des sauvegardes
    cat > /data/backups/check-backup-health.sh << 'EOF'
#!/bin/bash

BACKUP_DIR="/data/backups"
LOG_FILE="$BACKUP_DIR/logs/health-check.log"

check_recent_backup() {
    local backup_type="$1"
    local max_age_hours="$2"
    
    local latest_backup=$(find "$BACKUP_DIR/$backup_type" -name "backup_*" -type d -mtime -1 | head -1)
    
    if [ -z "$latest_backup" ]; then
        echo "ALERTE: Aucune sauvegarde $backup_type récente trouvée" | tee -a "$LOG_FILE"
        return 1
    fi
    
    local backup_age=$(find "$latest_backup" -mtime +0 -mtime -1 | wc -l)
    if [ "$backup_age" -eq 0 ]; then
        echo "ALERTE: Sauvegarde $backup_type trop ancienne" | tee -a "$LOG_FILE"
        return 1
    fi
    
    echo "OK: Sauvegarde $backup_type récente trouvée" | tee -a "$LOG_FILE"
    return 0
}

# Vérifications
echo "=== Vérification de santé des sauvegardes - $(date) ===" >> "$LOG_FILE"

check_recent_backup "daily" 25
check_recent_backup "weekly" 168

# Vérifier l'espace disque
df -h "$BACKUP_DIR" | awk 'NR==2 {
    if(int($5) > 90) {
        print "ALERTE CRITIQUE: Espace disque très faible: " $5 " utilisé"
    } else if(int($5) > 80) {
        print "ATTENTION: Espace disque faible: " $5 " utilisé"  
    } else {
        print "OK: Espace disque suffisant: " $5 " utilisé"
    }
}' | tee -a "$LOG_FILE"

echo "=== Fin de vérification ===" >> "$LOG_FILE"
EOF
    
    chmod +x /data/backups/check-backup-health.sh
    
    # Ajouter la vérification de santé au cron
    local temp_cron=$(mktemp)
    crontab -l > "$temp_cron"
    echo "# Vérification de santé des sauvegardes à 6h00" >> "$temp_cron"
    echo "0 6 * * * /data/backups/check-backup-health.sh" >> "$temp_cron"
    crontab "$temp_cron"
    rm "$temp_cron"
    
    log "SUCCESS" "Monitoring configuré"
}

# Configuration des alertes
setup_alerts() {
    log "INFO" "Configuration des alertes..."
    
    # Script d'alerte simple (peut être étendu avec email/Slack/etc.)
    cat > /data/backups/send-alert.sh << 'EOF'
#!/bin/bash

ALERT_TYPE="$1"
MESSAGE="$2"
TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')

# Log local
echo "[$TIMESTAMP] ALERTE $ALERT_TYPE: $MESSAGE" >> /data/backups/logs/alerts.log

# Notification système
logger -t "ai-stack-backup" "ALERTE $ALERT_TYPE: $MESSAGE"

# TODO: Ajouter notification email/Slack si configuré
# if [ -n "$BACKUP_NOTIFICATION_EMAIL" ]; then
#     echo "$MESSAGE" | mail -s "AI Stack Backup Alert" "$BACKUP_NOTIFICATION_EMAIL"
# fi
EOF
    
    chmod +x /data/backups/send-alert.sh
    
    log "SUCCESS" "Système d'alertes configuré"
}

# Test de la configuration
test_backup_system() {
    log "INFO" "Test du système de sauvegarde..."
    
    # Test d'une sauvegarde rapide
    log "INFO" "Exécution d'un test de sauvegarde..."
    
    if cd "$PROJECT_DIR" && sudo -u ubuntu "$BACKUP_SCRIPT" daily; then
        log "SUCCESS" "Test de sauvegarde réussi"
    else
        log "ERROR" "Échec du test de sauvegarde"
        return 1
    fi
    
    # Vérifier que les fichiers ont été créés
    if [ -d "/data/backups/latest" ]; then
        log "SUCCESS" "Répertoire de sauvegarde créé"
        log "INFO" "Contenu: $(ls -la /data/backups/latest/)"
    else
        log "ERROR" "Répertoire de sauvegarde non créé"
        return 1
    fi
}

# Affichage du résumé
show_summary() {
    log "SUCCESS" "=== CONFIGURATION TERMINÉE ==="
    echo
    echo "📋 RÉSUMÉ DE LA CONFIGURATION:"
    echo "  • Sauvegardes quotidiennes: 2h00"
    echo "  • Sauvegardes hebdomadaires: Dimanche 3h00"  
    echo "  • Sauvegardes mensuelles: 1er du mois 4h00"
    echo "  • Vérification santé: 6h00"
    echo "  • Répertoire: /data/backups/"
    echo "  • Rétention: 30 jours"
    echo
    echo "🔧 COMMANDES UTILES:"
    echo "  • Sauvegarde manuelle: sudo $BACKUP_SCRIPT daily"
    echo "  • Vérifier cron: crontab -l"
    echo "  • Logs: tail -f /data/backups/logs/cron.log"
    echo "  • Santé: /data/backups/check-backup-health.sh"
    echo
    echo "⚠️  IMPORTANT:"
    echo "  • Les sauvegardes sont stockées dans /data/backups/"
    echo "  • Vérifiez régulièrement les logs"
    echo "  • Testez la restauration périodiquement"
    echo
}

# Fonction principale
main() {
    log "INFO" "=== CONFIGURATION DES SAUVEGARDES AUTOMATIQUES ==="
    
    check_prerequisites
    setup_directories
    setup_cron_jobs
    setup_monitoring
    setup_alerts
    test_backup_system
    show_summary
    
    log "SUCCESS" "Configuration terminée avec succès!"
}

# Exécution
main "$@"
