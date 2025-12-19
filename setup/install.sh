#!/bin/bash

# Run: "chmod +x install.sh"
# And: "./install.sh"

# Then "make create" (lance la stack)

set -e

echo "🚀 Starting setup for local dev environment (Docker + Make + Caddy)..."

# Update system
sudo apt update
sudo apt upgrade -y

# Install dependencies
sudo apt install -y \
    ca-certificates \
    curl \
    gnupg \
    lsb-release \
    make

# Install Docker (official way)
if ! command -v docker &> /dev/null; then
  echo "🐳 Installing Docker..."
  curl -fsSL https://get.docker.com | sudo sh
else
  echo "🐳 Docker already installed."
fi

# Enable Docker without sudo
sudo groupadd docker || true
sudo usermod -aG docker $USER
echo "🔁 Please log out and log back in for Docker group changes to apply."

# Install Docker Compose plugin
if ! docker compose version &> /dev/null; then
  echo "🧩 Installing Docker Compose plugin..."
  DOCKER_CONFIG=${DOCKER_CONFIG:-$HOME/.docker}
  mkdir -p $DOCKER_CONFIG/cli-plugins
  curl -SL https://github.com/docker/compose/releases/download/v2.24.4/docker-compose-linux-x86_64 \
    -o $DOCKER_CONFIG/cli-plugins/docker-compose
  chmod +x $DOCKER_CONFIG/cli-plugins/docker-compose
else
  echo "🧩 Docker Compose plugin already installed."
fi

# Install Caddy (official Linux install)
# Commented out: Caddy is now managed via Docker Compose
# if ! command -v caddy &> /dev/null; then
#  echo "🌐 Installing Caddy..."
#  sudo apt install -y debian-keyring debian-archive-keyring apt-transport-https
#  curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/gpg.key' | sudo gpg --dearmor -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg
#  curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt' | sudo tee /etc/apt/sources.list.d/caddy-stable.list
#  sudo apt update
#  sudo apt install caddy -y
# else
#  echo "🌐 Caddy already installed."
# fi

echo "✅ All tools installed successfully!"
echo "👉 Log out and back in to use Docker without sudo."
