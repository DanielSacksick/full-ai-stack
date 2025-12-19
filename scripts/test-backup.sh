#!/bin/bash

# Test simple de sauvegarde
set -euo pipefail

echo "=== TEST DE SAUVEGARDE ==="
echo "Date: $(date)"

# Charger l'environnement
cd /data/local-package-v6
source .env

echo "✓ Variables d'environnement chargées"
echo "  POSTGRES_USER: $POSTGRES_USER"

# Tester Docker
if docker ps --format "table {{.Names}}" | grep -q "postgres"; then
    echo "✓ Conteneur PostgreSQL en cours d'exécution"
else
    echo "✗ Conteneur PostgreSQL non trouvé"
    exit 1
fi

# Créer répertoire de test
TEST_DIR="/data/backups/test_$(date +%Y%m%d_%H%M%S)"
mkdir -p "$TEST_DIR"
echo "✓ Répertoire de test créé: $TEST_DIR"

# Test sauvegarde PostgreSQL
echo "Test de sauvegarde PostgreSQL..."
if docker exec postgres pg_dumpall -U "$POSTGRES_USER" | gzip > "$TEST_DIR/test_postgres.sql.gz"; then
    echo "✓ Sauvegarde PostgreSQL réussie"
    
    # Vérifier l'intégrité
    if gunzip -t "$TEST_DIR/test_postgres.sql.gz"; then
        echo "✓ Intégrité vérifiée"
    else
        echo "✗ Fichier corrompu"
        exit 1
    fi
else
    echo "✗ Échec de la sauvegarde PostgreSQL"
    exit 1
fi

# Test sauvegarde volume
echo "Test de sauvegarde d'un volume..."
if docker run --rm \
    -v "local-package-v3_n8n_storage":/source:ro \
    -v "$TEST_DIR":/backup \
    alpine tar czf "/backup/test_volume.tar.gz" -C /source .; then
    echo "✓ Sauvegarde de volume réussie"
else
    echo "✗ Échec de la sauvegarde de volume"
    exit 1
fi

# Statistiques
echo
echo "=== RÉSULTATS ==="
echo "Répertoire: $TEST_DIR"
echo "Contenu:"
ls -lh "$TEST_DIR"
echo
echo "Taille totale: $(du -sh "$TEST_DIR" | cut -f1)"

echo
echo "✅ Test de sauvegarde réussi!"
echo "Vous pouvez supprimer le répertoire de test: rm -rf $TEST_DIR"
