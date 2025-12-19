#!/bin/bash
# Script pour configurer les sauvegardes automatiques via cron

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_SCRIPT="$SCRIPT_DIR/scripts/backup-enhanced.sh"

echo "🔧 Configuration des sauvegardes automatiques..."

# Vérifier que le script de backup existe
if [ ! -f "$BACKUP_SCRIPT" ]; then
    echo "❌ Script de backup introuvable: $BACKUP_SCRIPT"
    exit 1
fi

# Rendre le script exécutable
chmod +x "$BACKUP_SCRIPT"

# Créer les répertoires de backup
mkdir -p /data/backups/{daily,weekly,monthly,logs,temp}

# Sauvegarder le crontab actuel
TEMP_CRON=$(mktemp)
crontab -l 2>/dev/null > "$TEMP_CRON" || true

# Supprimer les anciennes entrées de backup AI Stack si elles existent
sed -i '/# AI Stack Backup/d' "$TEMP_CRON" || true
sed -i '/backup-enhanced.sh/d' "$TEMP_CRON" || true

# Ajouter les nouvelles tâches de backup
cat >> "$TEMP_CRON" << EOF

# AI Stack Backup - Sauvegardes automatiques
# Sauvegarde hebdomadaire le dimanche à 3h00 du matin
0 3 * * 0 cd $SCRIPT_DIR && $BACKUP_SCRIPT weekly >> /data/backups/logs/cron-weekly.log 2>&1

# Sauvegarde quotidienne à 2h00 du matin
0 2 * * * cd $SCRIPT_DIR && $BACKUP_SCRIPT daily >> /data/backups/logs/cron-daily.log 2>&1

# Sauvegarde mensuelle le 1er de chaque mois à 4h00
0 4 1 * * cd $SCRIPT_DIR && $BACKUP_SCRIPT monthly >> /data/backups/logs/cron-monthly.log 2>&1

EOF

# Installer le nouveau crontab
crontab "$TEMP_CRON"
rm "$TEMP_CRON"

echo ""
echo "✅ Sauvegardes automatiques configurées !"
echo ""
echo "📋 Planning des sauvegardes :"
echo "  • Quotidienne : Tous les jours à 2h00"
echo "  • Hebdomadaire : Dimanche à 3h00"
echo "  • Mensuelle : 1er du mois à 4h00"
echo ""
echo "📁 Répertoire : /data/backups/"
echo "📝 Logs : /data/backups/logs/"
echo ""
echo "🔍 Vérifier les tâches cron :"
echo "  crontab -l | grep backup"
echo ""
echo "🧪 Tester une sauvegarde manuelle :"
echo "  $BACKUP_SCRIPT weekly"
echo ""
