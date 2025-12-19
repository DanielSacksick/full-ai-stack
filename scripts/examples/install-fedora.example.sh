#!/bin/bash

set -e

echo "🚀 Setting up Docker + Make + Caddy on Fedora..."

# Update
sudo dnf update -y

# Install core tools
sudo dnf install -y make curl policycoreutils

# Docker
sudo dnf install -y dnf-plugins-core
sudo dnf config-manager --add-repo https://download.docker.com/linux/fedora/docker-ce.repo
sudo dnf install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

# Start Docker
sudo systemctl start docker
sudo systemctl enable docker
sudo usermod -aG docker $USER

# Caddy
sudo dnf install -y 'dnf-command(copr)'
sudo dnf copr enable @caddy/caddy -y
sudo dnf install -y caddy

echo "✅ Fedora setup complete. Please log out and back in to apply Docker group permissions."