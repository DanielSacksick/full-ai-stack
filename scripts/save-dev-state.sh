#!/bin/bash
# Sauvegarde de l'état des services avant reboot

STATE_FILE="/data/local-package-v6/.dev-services-state.txt"

echo "💾 Sauvegarde de l'état des services..."

{
    echo "=== État sauvegardé le $(date) ==="
    echo ""
    echo "=== Processus Vite/Node actifs ==="
    ps aux | grep -E "(vite|node.*dist|tsx|dbgpt_server)" | grep -v grep
    echo ""
    echo "=== Ports écoutés ==="
    lsof -i :5670 -i :3080 -i :3090 | grep LISTEN
    echo ""
    echo "=== Conteneurs Docker ==="
    docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"
    echo ""
    echo "=== Répertoires de travail ==="
    echo "DB-GPT: /data/local-package-v6/DB-GPT"
    echo "LibreChat: /data/local-package-v6/DB-GPT/integrations/LibreChat"
} > "$STATE_FILE"

echo "✅ État sauvegardé dans: $STATE_FILE"
cat "$STATE_FILE"
