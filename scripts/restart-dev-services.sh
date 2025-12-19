#!/bin/bash
# Script de redémarrage des services de développement après reboot

set -e

echo "🚀 Redémarrage des services de développement..."

# Vérifier si Docker est disponible
echo "⏳ Attente de Docker..."
timeout=60
while ! docker info >/dev/null 2>&1; do
    timeout=$((timeout - 1))
    if [ $timeout -eq 0 ]; then
        echo "❌ Docker n'est pas disponible après 60 secondes"
        exit 1
    fi
    sleep 1
done
echo "✅ Docker est prêt"

# Redémarrer les conteneurs Docker
echo "🐳 Démarrage des conteneurs Docker..."
cd /data/local-package-v6
docker compose up -d

# Démarrer Trino
echo "🔧 Démarrage de Trino..."
cd /data/local-package-v6/infra/trino
docker compose -f docker-compose.trino.yml up -d

# Attendre que les services soient prêts
echo "⏳ Attente des services Docker..."
sleep 15

# Redémarrer DB-GPT (port 5670)
echo "🤖 Démarrage de DB-GPT..."
cd /data/local-package-v6/DB-GPT
export UV_CACHE_DIR=/data/local-package-v6/uv-cache
export PIP_CACHE_DIR=/data/local-package-v6/pip-cache
set -a && source .env && set +a
nohup ~/.local/bin/uv run dbgpt start webserver --config configs/dbgpt-proxy-openai.toml > /tmp/dbgpt.log 2>&1 &
echo "DB-GPT PID: $!"

# Attendre un peu
sleep 5

# Redémarrer LibreChat API (port 3080)
echo "💬 Démarrage de LibreChat API..."
cd /data/local-package-v6/DB-GPT/integrations/LibreChat
nohup npm run backend:dev > /tmp/librechat-api.log 2>&1 &
echo "LibreChat API PID: $!"

# Attendre un peu
sleep 5

# Redémarrer LibreChat Client Vite (port 3090)
echo "🎨 Démarrage de LibreChat Client..."
cd /data/local-package-v6/DB-GPT/integrations/LibreChat
nohup npm run frontend:dev > /tmp/librechat-client.log 2>&1 &
echo "LibreChat Client PID: $!"

echo ""
echo "✅ Tous les services ont été redémarrés !"
echo ""
echo "📊 Vérification des ports :"
sleep 3
lsof -i :5670 -i :3080 -i :3090 | grep LISTEN || echo "⚠️  Certains services n'ont pas encore démarré"

echo ""
echo "📝 Logs disponibles :"
echo "  - DB-GPT: /tmp/dbgpt.log"
echo "  - LibreChat API: /tmp/librechat-api.log"
echo "  - LibreChat Client: /tmp/librechat-client.log"
