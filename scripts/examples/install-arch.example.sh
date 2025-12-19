#!/bin/bash

set -e

echo "🚀 Setting up Docker + Make + Caddy on Arch Linux..."

# Update
sudo pacman -Syu --noconfirm

# Install packages
sudo pacman -S --noconfirm docker make caddy

# Enable Docker
sudo systemctl start docker
sudo systemctl enable docker
sudo usermod -aG docker $USER

echo "✅ Arch setup complete. Log out and log back in to use Docker without sudo."
