#!/bin/bash

# When running locally

echo "🔧 Adding local service domains to /etc/hosts..."

sudo tee -a /etc/hosts > /dev/null <<EOL
127.0.0.1 flowise.localhost
127.0.0.1 n8n.localhost
127.0.0.1 webui.localhost
127.0.0.1 studio.localhost
127.0.0.1 rest.localhost
127.0.0.1 appflowy.localhost
127.0.0.1 saas.localhost
127.0.0.1 qdrant.localhost
127.0.0.1 searx.localhost
127.0.0.1 ollama.localhost
EOL

echo "✅ /etc/hosts updated."
