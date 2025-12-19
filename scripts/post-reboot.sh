#!/bin/bash
# Script à exécuter manuellement après le reboot

echo "🔄 Post-Reboot - Redémarrage des services..."
echo ""

# Attendre que l'utilisateur soit prêt
read -p "Appuyez sur Entrée pour démarrer les services..."

# Exécuter le script de redémarrage
/data/local-package-v6/restart-dev-services.sh

echo ""
echo "✅ Services redémarrés !"
echo ""
echo "📊 Vérification rapide :"
docker ps --format "table {{.Names}}\t{{.Status}}" | head -10
echo ""
echo "🔍 Ports des services de dev :"
lsof -i :5670 -i :3080 -i :3090 2>/dev/null | grep LISTEN || echo "⚠️  Services de dev pas encore démarrés"
